import Foundation
import Testing
import TirCore

@Test func romaji() {
    let engine = Engine()
    for (keys, reading) in [
        ("kanji", "かんじ"), ("nihon", "にほん"), ("konnichiha", "こんにちは"),
        ("n'ya", "んや"), ("gakkou", "がっこう"), ("matcha", "まっちゃ"),
        ("shashin", "しゃしん"), ("xtu", "っ"), ("katakana,ne.", "かたかな、ね。"),
        ("カタカナ", "かたかな"), ("nyuuryoku", "にゅうりょく"),
        ("xtsu", "っ"), ("nka", "んか"), ("n🙂", "ん🙂"),
        ("KaQ", "かQ"), ("-12,345.67,nyu", "-12,345.67、にゅ")
    ] {
        #expect(engine.reading(keys) == reading)
    }
    #expect(engine.reading("カ\u{3099}\r\n").utf8.elementsEqual("か\u{3099}\r\n".utf8))
    #expect(engine.reading("shashin", final: false) == "しゃしn")
    #expect(engine.reading("ky", final: false) == "ky")
    #expect(engine.candidates("kyouh").first?.text == "きょうh")
    #expect(engine.candidates("kyoush").first?.text == "きょうsh")
}

@Test func pathsPreserveRawInput() {
    let engine = Engine()
    let keys = "kyouhagithubnipushshita"
    let paths = engine.candidates(keys)
    #expect(paths.first?.text == "今日はGitHubにpushした")
    #expect(paths.allSatisfy { $0.segments.map(\.raw).joined() == keys })
    #expect(Set(paths.map(\.text)).count == paths.count)
    #expect(paths.map(\.cost) == paths.map(\.cost).sorted())
    #expect(engine.candidates("kyouha").first?.segments.map(\.text) == ["今日", "は"])
    #expect(engine.lattice(keys)[6].contains { $0.text == "GitHub" })
    #expect(engine.candidates("").isEmpty)
    #expect(engine.candidates("kyou", limit: 0).isEmpty)
    #expect(engine.candidates("キョウ", limit: 1).map(\.text) == ["今日"])
    let variants = engine.candidates("kyou").map(\.text)
    #expect(["今日", "きょう", "キョウ", "kyou"].allSatisfy(variants.contains))
}

@Test func builtinDictionaryConvertsWorkPhrases() {
    let engine = Engine()
    #expect(engine.candidates("kaishanokaigi").first?.text == "会社の会議")
    #expect(engine.candidates("ekiniatsumaru").first?.text == "駅に集まる")
    #expect(engine.candidates("ko-dowonaosu").first?.text == "コードを直す")
    #expect(engine.candidates("naosu").prefix(2).map(\.text) == ["直す", "治す"])
}

@Test func suggestions() {
    let engine = Engine()
    #expect(engine.completion("gith") == "GitHub")
    #expect(engine.candidates("onegiasimasu").contains { $0.text == "お願いします" })
    #expect(engine.candidates("githbu").contains { $0.text == "GitHub" })
    for raw in ["https://example.com", "abc@example.com", "myFile", "~/a/b", "foo_bar", "abc", "xyz"] {
        #expect(engine.candidates(raw).first?.text == raw)
    }
    #expect(engine.candidates("2026/12/29").contains { $0.text == "2026年12月29日" })
}

@Test(arguments: [String.Encoding.utf8, .utf16LittleEndian, .utf16BigEndian])
func userDictionaryAcceptsByteOrderMarks(encoding: String.Encoding) throws {
    let user = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: user) }
    try "\u{FEFF}フガ\t登録確認🙂\t名詞\r\n# comment\r\n\r\nふが\t追加語\r\n".write(
        to: user, atomically: true, encoding: encoding)
    let engine = try Engine(dictionary: nil, userDictionary: user)
    #expect(engine.candidates("fuga").prefix(2).map(\.text) == ["登録確認🙂", "追加語"])
}

@Test func configuredEngineRecoversFromBrokenDictionaryFiles() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let dictionary = root.appending(path: "dictionary.bin")
    let user = root.appending(path: "user.tsv")
    let registration = "fruittest\t林檎検査\n"
    try "てすと\t0\t0\t-5000\t検査辞書\n".write(
        to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: dictionary)
    try registration.write(to: user, atomically: true, encoding: .utf8)

    let custom = Engine.configured(directory: root)
    #expect(custom.candidates("tesuto").contains { $0.text == "検査辞書" })
    #expect(custom.candidates("fruittest").first?.text == "林檎検査")

    let rows = registration + "a\tb"
    let utf16 = try #require(("\u{FEFF}" + rows).data(using: .utf16LittleEndian))
    let utf32 = try #require(rows.data(using: .utf32))
    for broken in [Data((registration + "malformed\n").utf8), Data(rows.utf8) + [0xFF],
                   utf16 + [0], utf16 + [0, 0xD8], utf32, Data("a\0\t\0b\0".utf8)] {
        try broken.write(to: user)
        let withoutUser = Engine.configured(directory: root)
        #expect(withoutUser.candidates("tesuto").contains { $0.text == "検査辞書" })
        #expect(!withoutUser.candidates("fruittest").contains { $0.text == "林檎検査" })
        #expect(throws: CocoaError.self) { try Engine(dictionary: dictionary, userDictionary: user) }
    }

    try registration.write(to: user, atomically: true, encoding: .utf8)
    try Data("TIR1".utf8).write(to: dictionary, options: .atomic)
    let withoutCustom = Engine.configured(directory: root)
    #expect(withoutCustom.candidates("kyou").contains { $0.text == "今日" })
    #expect(withoutCustom.candidates("fruittest").first?.text == "林檎検査")
}

@Test func dictionaryLookupAndConnections() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    let user = root.appending(path: "user.tsv")
    try ("てすと\t1\t1\t100\t試験\nてすと\t0\t0\t400\tテスト済\nあ\t0\t0\t0\tあ\n"
         + "げんかん\t1\t1\t5000\t玄関\n"
         + "あい\t0\t0\t-200\t愛\nあいさつ\t0\t0\t-300\t挨拶\nあお\t0\t0\t-200\t青\n"
         + "あが\t0\t0\t-500\t読み甲\nあか\u{3099}\t0\t0\t-500\t読み乙\n").write(
        to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "2\n0\n600\n500\n0\n".write(
        to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    let longKey = String(repeating: "x", count: 32)
    let longKana = String(repeating: "た", count: 64)
    try ("# header\nきょう\t強力\t名詞\ntir\ttir入力\n\(longKey)\t長い登録語\n"
         + "\(longKey)x\tASCII上限外\n\(longKana)\t仮名上限\n\(longKana)た\t仮名上限外\n"
         + "ピャ\t短い登録語\nぴゃぴゃ\t長い仮名\nABCDEF\t短い英字\nabcdefgh\t長い英字\n").write(
        to: user, atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: user)
    #expect(engine.candidates("tesuto").first?.text == "テスト済")
    let entrance = engine.candidates("genkan").map(\.text)
    #expect(entrance.first == "玄関")
    #expect(entrance.contains("変換"))
    #expect(engine.candidates("heknan").first?.text == "変換")
    #expect(engine.candidates("ai").first?.text == "愛")
    #expect(engine.candidates("aisatsu").first?.text == "挨拶")
    #expect(engine.candidates("ao").first?.text == "青")
    var composition = Composition(engine: engine)
    composition.handle(.text("あが"))
    #expect(composition.candidates == engine.candidates("あが"))
    #expect(composition.candidates.first?.text == "読み甲")
    composition.handle(.backspace)
    composition.handle(.text("か\u{3099}"))
    #expect(composition.candidates == engine.candidates("あか\u{3099}"))
    #expect(composition.candidates.first?.text == "読み乙")
    #expect(engine.candidates("abc").first?.text == "abc")
    #expect(engine.candidates("kyou").first?.text == "強力")
    #expect(engine.candidates("tir").first?.text == "tir入力")
    #expect(engine.candidates(longKey).first?.text == "長い登録語")
    #expect(engine.lattice(longKey + "x")[0].allSatisfy { $0.text != "ASCII上限外" })
    let kanaEdges = engine.lattice(longKana + "た")[0]
    #expect(kanaEdges.contains { $0.text == "仮名上限" })
    #expect(kanaEdges.allSatisfy { $0.text != "仮名上限外" })
    let matching = engine.lattice("pyapya")[0].filter { $0.cost == -500 }
    #expect(matching.map(\.text) == ["短い登録語", "長い仮名"])
    #expect(matching.map { $0.segments.first?.raw } == ["pya", "pyapya"])
    #expect(engine.lattice("abcdefgh")[0].filter { $0.cost == -500 }.map(\.text) == ["短い英字", "長い英字"])
    try FileManager.default.removeItem(at: root.appending(path: "connection_single_column.txt"))
    try Engine.buildDictionary(from: root, to: file)
    let noMatrix = try Engine(dictionary: file, userDictionary: nil)
    #expect(noMatrix.candidates("tesuto").contains { $0.text == "試験" })
    #expect(noMatrix.candidates("kyouhagithubnipushshita").first?.text == "今日はGitHubにpushした")
    try Data([1, 0, 2]).write(to: file, options: .atomic)
    #expect(throws: (any Error).self) { try Engine(dictionary: file, userDictionary: nil) }
}

@Test func invalidReadingCorrectionsDoNotReplaceTheDictionary() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let source = root.appending(path: "dictionary00.txt")
    let output = root.appending(path: "dictionary.bin")
    let corrections = root.appending(path: "reading_correction.tsv")
    try "あ\t0\t0\t0\t亜\n".write(to: source, atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: output)
    let original = try Data(contentsOf: output)
    try "い\t0\t0\t0\t井\n".write(to: source, atomically: true, encoding: .utf8)
    for line in ["", "単語\tごどく", "\tごどく\tたんご", "単語\t\tたんご", "単語\tごどく\t",
                 "単語\tごどく\tたんご\t余分", "単語\tcode\tたんご", "単語\tごどく\t\0", "単\0語\tごどく\tたんご",
                 "単語\tごどく\tたんご\n壊れた行"] {
        try line.write(to: corrections, atomically: true, encoding: .utf8)
        #expect(throws: CocoaError.self) { try Engine.buildDictionary(from: root, to: output) }
        #expect(try Data(contentsOf: output) == original)
    }
    try "単語\tごどく\tたんご".write(to: corrections, atomically: true, encoding: .utf8)
    try "\tごどく\t0\t0\t0\t衝突\n".write(to: source, atomically: true, encoding: .utf8)
    #expect(throws: CocoaError.self) { try Engine.buildDictionary(from: root, to: output) }
    #expect(try Data(contentsOf: output) == original)
}

@Test func userDictionaryMatchesKanaAcrossRomajiPieces() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    let user = root.appending(path: "user.tsv")
    try "あ\t0\t0\t0\tあ\n".write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try "ka\tか\nv\t\u{3099}\nz.\t☆\nz/\t★\nzh\tぞ\nzlib\tか\n".write(
        to: root.appending(path: "romanji-hiragana.tsv"), atomically: true, encoding: .utf8)
    try "ガ\t登録語\n☆\t星印\n★\t黒星\nzlib2\t圧縮試験\nzh-TW\t台湾華語\n".write(to: user, atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: user)
    #expect(engine.candidates("kav").first?.text == "登録語")
    #expect(engine.reading("zhmi") == "ぞmi")
    #expect(engine.candidates("zlib").first?.text == "か")
    let fallback = try Engine(dictionary: nil, userDictionary: user)
    #expect(fallback.candidates("zlib2").first?.text == "圧縮試験")
    #expect(fallback.candidates("zh-TW").first?.text == "台湾華語")
    for (keys, symbol, expected) in [("z.", "☆", "星印"), ("z/", "★", "黒星"), ("z,", "z,", "z,")] {
        #expect(engine.reading(keys) == symbol)
        var session = Composition(engine: engine, live: true)
        for key in keys { session.handle(.text(String(key))) }
        #expect(session.handle(.enter) == expected)
    }
}
