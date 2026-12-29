import Foundation
import Testing
import TirCore

@Test(arguments: [
    ("bundlerdenyuuryoku", "Bundlerで入力"),
    ("rspecnoshigoto", "RSpecの仕事"),
    ("rubocopdejissou", "RuboCopで実装"),
    ("jsonnohenkan", "JSONの変換"),
    ("UIwojissou", "UIを実装"),
    ("Hanaminojissou", "Hanamiの実装"),
    ("firefoxdeyomu", "Firefoxで読む"),
    ("spreadsheetwoyomu", "spreadsheetを読む"),
    ("releasewoyomu", "releaseを読む"),
    ("sedwoyomu", "sedを読む"),
    ("macOSwoyomu", "macOSを読む"),
    ("kyouhaiPhonenoshigoto", "今日はiPhoneの仕事"),
    ("iOSwoyomu", "iOSを読む"),
    ("irbdenyuuryoku", "irbで入力"),
    ("Issuewoyomu", "Issueを読む"),
    ("issuewoyomu", "issueを読む"),
    ("rakewoyomu", "rakeを読む"),
    ("localhostdekaihatsu", "localhostで開発"),
    ("pytorchdejissou", "PyTorchで実装"),
    ("10.0.0.1nipingsuru", "10.0.0.1にpingする"),
])
func englishVocabularyInJapanese(keys: String, expected: String) {
    #expect(Engine().candidates(keys).first?.text == expected)
}

@Test func englishVocabularyKeepsRawSegments() {
    let keys = "kyouhaIssuewoyomu"
    let engine = Engine()
    let segments = engine.candidates(keys).first?.segments
    #expect(segments?.map(\.raw).joined() == keys)
    #expect(segments?.contains(Segment(raw: "Issue", text: "Issue")) == true)
    #expect(engine.lattice(keys).first?.contains { $0.text == keys } == true)
}

@Test(arguments: ["iPhone", "macOSwoqzx", "autoCommit"])
func englishVocabularyKeepsLiteralInput(keys: String) {
    #expect(Engine().candidates(keys).first?.text == keys)
}

@Test func englishVocabularyCompletion() {
    #expect(Engine().completion("gemfi") == "Gemfile")
    #expect(Engine().completion("pyt") == "Python")
    #expect(Engine().completion("pyto") == "PyTorch")
}

@Test(arguments: [
    ("kyouha", "今日は"),
    ("ashitanoasa", "明日の朝"),
    ("sushiwotaberu", "寿司を食べる"),
    ("ui", "うい"),
    ("mise", "みせ"),
    ("deno", "での"),
    ("hanami", "はなみ"),
    ("rake", "らけ"),
    ("pinku", "ぴんく"),
    ("darakenoshigoto", "だらけのしごと"),
    ("hashirakereba", "はしらければ"),
])
func englishVocabularyKeepsJapaneseCandidates(keys: String, expected: String) {
    #expect(Engine().candidates(keys).first?.text == expected)
}

@Test func englishVocabularyKeepsKanaSyllablesIntact() {
    let candidates = Engine().candidates("sedai", limit: 64)
    #expect(candidates.first?.text == "せだい")
    #expect(!candidates.contains { $0.segments.first?.text == "sed" })
}

@Test(arguments: [
    ("ippen", "IP"),
    ("ippunn", "IP"),
    ("ippunkan", "IP"),
    ("ossan", "OS"),
    ("oshiete", "OS"),
    ("pingu", "ping"),
    ("pingyou", "ping"),
])
func englishVocabularyKeepsKanaConsonants(keys: String, acronym: String) {
    #expect(!Engine().lattice(keys)[0].contains { $0.text == acronym })
}

@Test(arguments: [("IPpen", "IP"), ("OSsan", "OS")])
func englishVocabularyAllowsExplicitAcronyms(keys: String, acronym: String) {
    #expect(Engine().lattice(keys)[0].contains { $0.text == acronym })
}

@Test func lowercaseAICompetesAsANoun() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    try """
    えーあい\t1\t1\t5000\tエーアイ
    あい\t2\t2\t2000\t会い
    ます\t3\t3\t200\tます
    たい\t3\t3\t200\tたい
    あいたい\t1\t1\t1750\t相対
    とりひき\t2\t1\t1000\t取引
    に\t1\t1\t200\tに
    いく\t1\t1\t800\t行く
    あいにいく\t2\t2\t2400\t会いに行く
    の\t1\t1\t200\tの
    はなし\t1\t1\t1000\t話
    """.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    let connections = [0, 0, 0, 0, 0, 0, 0, 3000, 0, 0, 0, 0, 0, 0, 3000, 0]
    try (["4"] + connections.map(String.init)).joined(separator: "\n").write(
        to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)

    let candidates = engine.candidates("aimasu")
    #expect(candidates.first?.text == "会います")
    #expect(candidates.contains { $0.segments.first == Segment(raw: "ai", text: "AI") })
    #expect(engine.candidates("AI").first?.text == "AI")
    #expect(engine.candidates("AImasu").first?.text == "AIます")
    #expect(engine.candidates("ai").first?.text == "AI")
    #expect(engine.candidates("ainohanashi").first?.text == "AIの話")
    #expect(engine.candidates("aitai").first?.text == "会いたい")
    #expect(engine.candidates("あいtaい").first?.text == "会いたい")
    #expect(engine.candidates("aitaitorihiki").first?.text == "相対取引")
    #expect(engine.candidates("ainiiku").first?.text == "会いに行く")
    #expect(engine.candidates("AIniiku").first?.text == "AIに行く")
}
