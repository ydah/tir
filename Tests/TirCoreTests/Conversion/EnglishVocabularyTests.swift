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
    ("mainnima-jisuru", "mainにマージする"),
    ("aimoderu", "AIモデル"),
    ("10.0.0.1nipingsuru", "10.0.0.1にpingする"),
    ("node.jswoyomu", "node.jsを読む"),
    ("vscodedekaku", "VSCodeで書く"),
    ("gitlabdejissou", "GitLabで実装"),
    ("bitbucketwotsukau", "Bitbucketを使う"),
    ("verceldekaihatsu", "Vercelで開発"),
    ("confluencewoyomu", "Confluenceを読む"),
    ("Jiranoshigoto", "Jiraの仕事"),
    ("jirawotsukau", "Jiraを使う"),
    ("awsdekaihatsu", "AWSで開発"),
    ("IMEdenyuuryoku", "IMEで入力"),
    ("imewojissou", "IMEを実装"),
    ("kyouhaDockerComposedekaihatsu", "今日はDocker Composeで開発"),
    ("kyouhadockercomposedekaihatsu", "今日はDocker Composeで開発"),
])
func englishVocabularyInJapanese(keys: String, expected: String) {
    #expect(Engine().candidates(keys).first?.text == expected)
}

@Test(arguments: [
    ("githubactions", "GitHub Actions"),
    ("githubcopilot", "GitHub Copilot"),
    ("dockercompose", "Docker Compose"),
    ("rubyonrails", "Ruby on Rails"),
    ("nodejs", "Node.js"),
    ("reactnative", "React Native"),
    ("visualstudiocode", "Visual Studio Code"),
    ("intellijidea", "IntelliJ IDEA"),
    ("GitHubActions", "GitHub Actions"),
    ("GitHubCopilot", "GitHub Copilot"),
    ("ReactNative", "React Native"),
    ("DockerCompose", "Docker Compose"),
    ("RubyonRails", "Ruby on Rails"),
    ("VisualStudioCode", "Visual Studio Code"),
    ("IntelliJIDEA", "IntelliJ IDEA"),
])
func productNamesInJapanese(keys: String, name: String) {
    var session = Composition(engine: Engine(), live: true)
    for key in keys + "wotsukau" { session.handle(.text(String(key))) }
    #expect(session.marked == name + "を使う")
    #expect(session.handle(.space) == "")
    #expect(session.candidates.first?.segments.first == Segment(raw: keys, text: name))
    #expect(session.handle(.enter) == name + "を使う")

    session.handle(.text(String(keys.dropLast())))
    #expect(session.handle(.tab) == name)
    session.handle(.text(keys))
    session.handle(.function(10))
    #expect(session.handle(.enter) == keys)
}

@Test(arguments: [".", "。"], [false, true])
func capitalizedProductsInConsecutiveSentences(period: String, eager: Bool) {
    let input = "GitHubActionswotsukau" + period + "ReactNativewotsukau" + period
    var session = Composition(engine: Engine(), live: true, autoCommit: true, eagerPreviewCandidates: eager)
    for key in input { session.handle(.text(String(key))) }
    #expect(session.handle(.space) == "")
    #expect(session.candidates.first?.segments.map(\.raw).joined() == input)
    #expect(session.handle(.enter) == "GitHub Actionsを使う。React Nativeを使う。")

    session.handle(.text(input))
    session.handle(.function(10))
    #expect(session.handle(.enter) == input)
}

@Test(arguments: [
    ("kyouhaGitHubActionswotsukau.ReactNativewotsukau.", "今日はGitHub Actionsを使う。React Nativeを使う。"),
    ("AWSwotsukau.ReactNativewotsukau.", "AWSを使う。React Nativeを使う。"),
    ("IMEwotsukau.GitHubActionswotsukau.", "IMEを使う。GitHub Actionsを使う。"),
    ("IMEwotsukau。GitHubActionswotsukau。", "IMEを使う。GitHub Actionsを使う。"),
], [false, true])
func productSentencesKeepJapanesePrefixesAndAcronyms(sample: (String, String), eager: Bool) {
    let (keys, expected) = sample
    let engine = Engine()
    #expect(engine.candidates(keys).first?.text == expected)
    var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: eager)
    for key in keys { #expect(session.handle(.text(String(key))) == "") }
    var direct = session
    #expect(direct.handle(.enter) == expected)
    #expect(session.handle(.space) == "")
    #expect(session.handle(.enter) == expected)
}

@Test(arguments: [".", "。"])
func pastProductSentenceKeepsYesterdayReading(period: String) throws {
    let engine = try previewEngine("""
    きのう	0	0	300	機能
    きのう	0	0	500	昨日
    きょう	0	0	300	今日
    は	0	0	100	は
    を	0	0	100	を
    つかった	0	0	300	使った
    つかう	0	0	300	使う
    やすみ	0	0	300	休み
    だった	0	0	100	だった
    """)
    let normal = "kinouhayasumidatta" + period + "kyouhatsukau" + period
    #expect(engine.candidates(normal).first?.text == "昨日は休みだった。今日は使う。")

    let keys = "kinouhaGitHubActionswotsukatta" + period + "ReactNativewotsukau" + period
    let expected = "昨日はGitHub Actionsを使った。React Nativeを使う。"
    #expect(engine.candidates(keys).first?.text == expected)
    var session = Composition(engine: engine, live: true)
    for key in keys { #expect(session.handle(.text(String(key))) == "") }
    #expect(session.handle(.enter) == expected)
}

@Test(arguments: [false, true])
func pastNarrativeKeepsYesterdayWithPunctuation(idleSearch: Bool) throws {
    let engine = try previewEngine("""
    きのう\t0\t0\t300\t機能
    きのう\t0\t0\t500\t昨日
    は\t0\t0\t100\tは
    やすみ\t0\t0\t300\t休み
    だった\t0\t0\t100\tだった
    じどうで\t0\t0\t300\t自動で
    ついかされた\t0\t0\t300\t追加された
    きょう\t0\t0\t300\t今日
    つかう\t0\t0\t300\t使う
    """)
    for (keys, expected) in [
        ("kinouhayasumidatta", "昨日は休みだった"),
        ("kinouhayasumidatta?", "昨日は休みだった?"),
        ("kinouhayasumidatta!", "昨日は休みだった!"),
        ("kinouhayasumidatta！？", "昨日は休みだった！？"),
        ("kinouhayasumidatta,", "昨日は休みだった、"),
        ("kinouhayasumidatta、?!", "昨日は休みだった、?!"),
        ("kinouhayasumidatta?kyouhatsukau", "昨日は休みだった?今日は使う"),
        ("kinouhajidoudetsuikasareta,kyouhatsukau", "機能は自動で追加された、今日は使う"),
        ("kinouhatsuikasareta?", "機能は追加された?"),
    ] {
        #expect(engine.candidates(keys).first?.text == expected, "\(keys)")
        var session = Composition(engine: engine, live: true)
        for key in keys {
            #expect(session.handle(.text(String(key))) == "")
            if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }
        }
        #expect(session.marked == expected, "\(keys)")
        #expect(session.handle(.enter) == expected, "\(keys)")
    }
}

@Test(arguments: ["GitHubActionswotsukau()", "GitHubActionswotsukau.yml", "GitLabnotion",
                  "GitHubActionswotsukau.ReactNativewotsukau.yml",
                  "GitHubActionswotsukau.ReactNativewotsukau()",
                  "ReactNativewotsukau.yomu()", "ReactNativewoyomu.zip", "ReactNativewoyomu.vue",
                  "ReactNativewoyomu.exe", "ReactNativewoyomu.tar.gz", "ReactNativewoyomu.bak"])
func capitalizedProductsKeepCodeWhileTyping(keys: String) {
    let engine = Engine()
    #expect(engine.candidates(keys).first?.text == keys)
    var session = Composition(engine: engine, live: true)
    for key in keys { session.handle(.text(String(key))) }
    #expect(session.marked == keys)
    var direct = session
    #expect(direct.handle(.enter) == keys)
    #expect(session.handle(.space) == keys + " ")
}

@Test func capitalizedProductsKeepLiteralChoices() {
    let keys = "GitHubActionswoyomu"
    var session = Composition(engine: Engine(), live: true)
    session.preferences = [keys: ["GitHubActionsを読む": 800]]
    for key in keys { session.handle(.text(String(key))) }
    #expect(session.handle(.space) == "")
    #expect(session.marked == "GitHubActionsを読む")
    #expect(session.choices.contains("GitHub Actionsを読む"))
    session.handle(.function(10))
    #expect(session.handle(.enter) == keys)
}

@Test func productNamesRespectUserDictionary() throws {
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    try "githubactions\t社内CI\n".write(to: file, atomically: true, encoding: .utf8)
    let engine = try Engine(dictionary: nil, userDictionary: file)
    #expect(engine.candidates("githubactionswotsukau").first?.text == "社内CIを使う")
    #expect(engine.candidates("GitHubActionswotsukau").first?.text == "社内CIを使う")
    #expect(engine.candidates("GitHubActionswotsukau.ReactNativewotsukau.").first?.text
            == "社内CIを使う。React Nativeを使う。")
}

@Test(arguments: [false, true])
func registeredProductsKeepSentenceAndCodePreviews(offerWhileTyping: Bool) throws {
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    try "githubactions\t社内CI\n".write(to: file, atomically: true, encoding: .utf8)
    let engine = try Engine(dictionary: nil, userDictionary: file)
    let first = "GitHubActionswotsukau"
    let second = "ReactNativewotsukau"

    for (keys, expected) in [
        (first + "." + second + ".", "社内CIを使う。React Nativeを使う。"),
        (first + "。" + second + "。", "社内CIを使う。React Nativeを使う。"),
        (first + "." + second + ".yml", first + "." + second + ".yml"),
        (first + "." + second + "()", first + "." + second + "()"),
    ] {
        var session = Composition(engine: engine, live: true)
        for key in keys {
            #expect(session.handle(.text(String(key))) == "")
            if offerWhileTyping {
                session.offer(engine.candidates(session.raw, limit: Composition.searchLimit), generation: session.generation)
            }
        }
        #expect(session.marked == expected)
        if keys != expected {
            #expect(session.handle(.space) == "")
            #expect(session.candidates.first?.segments.map(\.raw).joined() == keys)
            #expect(session.choices.contains("GitHub Actionsを使う。React Nativeを使う。"))
        }
        #expect(session.handle(.enter) == expected)

        session.handle(.text(keys))
        session.handle(.function(10))
        #expect(session.handle(.enter) == keys)
    }
}

@Test func registeredTechnicalIdentifiersRespectLiteralBoundaries() throws {
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    try """
    github\t社内サービス
    githubactions\t社内CI
    gpt4\t登録モデル
    railsnoapuriwotsukuru\t登録した文
    foo\t別名
    apikey\t鍵
    user_id\t利用者番号
    next.js\t登録製品
    .env\t環境設定
    foo-bar\tハイフン登録
    ko-hi-\t登録の飲料
    logs/next.js\tファイル
    https://next.js\tサイト
    foo@next.js\tメール
    2026-12-30\t登録の日付
    """.write(to: file, atomically: true, encoding: .utf8)
    let engine = try Engine(dictionary: nil, userDictionary: file)
    let base = Engine()

    for (raw, expected) in [
        ("GitHub", "社内サービス"),
        ("GitHubActions", "社内CI"),
        ("Railsnoapuriwotsukuru", "登録した文"),
        ("GPT4", "登録モデル"),
        ("ApiKey", "鍵"),
        ("USER_ID", "利用者番号"),
        ("next.js", "登録製品"),
        (".env", "環境設定"),
        ("foo-bar", "ハイフン登録"),
        ("ko-hi-", "登録の飲料"),
    ] {
        #expect(engine.candidates(raw).first?.text == expected)
        #expect(engine.lattice(raw)[0].filter { $0.text == expected }.map(\.segments)
                == [[Segment(raw: raw, text: expected)]])
    }
    #expect(engine.candidates("GitHubwotsukau").first?.text == "社内サービスを使う")
    #expect(engine.candidates("user_idwoyomu").first?.text == "利用者番号を読む")
    #expect(engine.candidates("user_idを").first?.text == "利用者番号を")

    for raw in ["foo_bar", "ApiKeyX", "ApiKeynote", "User_IDnote", "RailsnoapuriwotsukuruX",
                "logs/next.js", "https://next.js", "foo@next.js", "2026-12-30", "z/"] {
        #expect(engine.candidates(raw) == base.candidates(raw))
    }
    var session = Composition(engine: engine, live: true)
    for key in "GitHub" { session.handle(.text(String(key))) }
    #expect(session.marked == "社内サービス")
    session.handle(.function(10))
    #expect(session.handle(.enter) == "GitHub")
}

@Test(arguments: [false, true], [(false, false), (false, true), (true, false), (true, true)])
func registeredIdentifiersStayEditable(fallback: Bool, preview: (offerWhileTyping: Bool, eager: Bool)) throws {
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    let words = """
    User-ID\t利用者番号
    githubactions\t登録CI
    zk\t登録略称
    zkwokaku.rb\t登録名
    zkwokaku.rbwoyomu\t登録全文
    user_id\t登録ID
    GitHubActionswotsukau.swift\t登録ファイル
    """
    let engine: Engine
    if fallback {
        try words.write(to: file, atomically: true, encoding: .utf8)
        engine = try Engine(dictionary: nil, userDictionary: file)
    } else {
        engine = try previewEngine("""
        うせ\t0\t0\t100\t失せ
        を\t0\t0\t100\tを
        よむ\t0\t0\t100\t読む
        つかう\t0\t0\t100\t使う
        """, userWords: words)
    }

    for (raw, expected) in [
        ("User-ID", "利用者番号"),
        ("User-IDwoyomu", "利用者番号を読む"),
        ("User-IDをyomu", "利用者番号を読む"),
        ("GitHubActionswotsukau()", "GitHubActionswotsukau()"),
        ("GitHubActionswotsukau.go", "GitHubActionswotsukau.go"),
        ("githubactionswotsukau.go", "githubactionswotsukau.go"),
        ("githubactionswotsukau.py", "githubactionswotsukau.py"),
        ("ZKwoyomu", "登録略称を読む"),
        ("ZKwoyomu.go", "ZKwoyomu.go"),
        ("ZKwoyomu.rb", "ZKwoyomu.rb"),
        ("ZKwokaku.rb", "登録名"),
        ("ZKwokaku.rbwoyomu", "登録全文"),
        ("user_idwoyomu.go", "user_idwoyomu.go"),
        ("GitHubActionswotsukau.swift", "登録ファイル"),
        ("GitHubActionswotsukau.swiftwoyomu", "登録ファイルを読む"),
    ] {
        #expect(engine.candidates(raw).first?.text == expected)
        var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: preview.eager)
        for key in raw {
            #expect(session.handle(.text(String(key))) == "")
            if preview.offerWhileTyping {
                session.offer(engine.candidates(session.raw, limit: Composition.searchLimit), generation: session.generation)
            }
        }
        #expect(session.marked == expected)
        var converting = session
        if raw == expected {
            #expect(converting.handle(.space) == raw + " ")
        } else {
            #expect(converting.handle(.space) == "")
            #expect(converting.candidates.first?.segments.map(\.raw).joined() == raw)
            #expect(converting.handle(.enter) == expected)
        }
        #expect(session.handle(.enter) == expected)
    }

    let raw = "User-IDwoyomu"
    let chosen = "User-IDを読む"
    var saved = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: preview.eager)
    saved.preferences = [raw: [chosen: 800]]
    for key in raw {
        saved.handle(.text(String(key)))
        if preview.offerWhileTyping {
            saved.offer(engine.candidates(saved.raw, limit: Composition.searchLimit), generation: saved.generation)
        }
    }
    #expect(saved.marked == chosen)
    #expect(saved.handle(.enter) == chosen)
}

@Test func englishScanPreservesCorrectionOrderAndUserReadings() throws {
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    let reading = String(repeating: "z", count: 32)
    try """
    q\t一文字
    rest\t登録語
    \(reading)\t三十二文字
    \(reading)z\t三十三文字
    """.write(to: file, atomically: true, encoding: .utf8)
    let engine = try Engine(dictionary: nil, userDictionary: file)

    #expect(engine.lattice("Q")[0].contains { $0.text == "一文字" })
    #expect(engine.lattice("rest")[0].prefix(3).map(\.text) == ["REST", "test", "登録語"])
    let longChoices = engine.lattice(reading + "z")[0]
    #expect(longChoices.contains { $0.segments == [Segment(raw: reading, text: "三十二文字")] })
    #expect(!longChoices.contains { $0.text == "三十三文字" })
}

@Test func spaceConvertsJapaneseAfterEnglishWords() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    try """
    に\t1\t1\t1200\tに
    する\t1\t1\t3000\tする
    を\t1\t1\t1200\tを
    つかう\t1\t1\t3000\t使う
    かく\t1\t1\t3000\t書く
    おくる\t1\t1\t3000\t送る
    おくりました\t1\t1\t3000\t送りました
    """.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "2\n0\n0\n0\n0".write(to: root.appending(path: "connection_single_column.txt"),
                            atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)

    for (keys, expected) in [("typescriptnisuru", "TypeScriptにする"),
                             ("mysqlwotsukau", "MySQLを使う"),
                             ("htmlwokaku", "HTMLを書く"),
                             ("mailwookuru", "mailを送る"),
                             ("mailwookurimashita", "mailを送りました"),
                             ("emailwookuru", "emailを送る")] {
        #expect(engine.candidates(keys).first?.text == expected)
        var session = Composition(engine: engine, live: true, autoCommit: true)
        for key in keys { session.handle(.text(String(key))) }
        #expect(session.handle(.space) == "")
        #expect(session.handle(.enter) == expected)

        session.handle(.text(keys))
        session.handle(.function(10))
        #expect(session.handle(.enter) == keys)
    }

    var englishBiased = engine
    englishBiased.englishBias = 5000
    #expect(englishBiased.candidates("mysql").first?.text == "MySQL")
    for code in ["mysqldemo", "mysqldelete", "htmlwokaku.json", "mysqlWotsukau",
                 "https://example.com/mysqlwotsukau"] {
        #expect(engine.candidates(code).first?.text == code)
        #expect(englishBiased.candidates(code).first?.text == code)
    }
    #expect(engine.candidates("typescriptniqzx").first?.text == "typescriptniqzx")
    #expect(englishBiased.candidates("typescriptniqzx").first?.text == "TypeScriptにqzx")
}

@Test(arguments: ["githubactions()", "githubactions-test", "GITHUBactions", "githubactions2"])
func productNamesKeepCodeUnspaced(keys: String) {
    #expect(Engine().candidates(keys).first?.text.contains("GitHub Actions") == false)
}

@Test func englishVocabularyKeepsRawSegments() {
    let keys = "kyouhaIssuewoyomu"
    let engine = Engine()
    let segments = engine.candidates(keys).first?.segments
    #expect(segments?.map(\.raw).joined() == keys)
    #expect(segments?.contains(Segment(raw: "Issue", text: "Issue")) == true)
    #expect(engine.lattice(keys).first?.contains { $0.text == keys } == true)
}

@Test(arguments: ["iPhone", "macOSwoqzx", "autoCommit", "githubActions", "node.js",
                  "mail", "email", "mail/send", "https://example.com/mail", "mail@example.com",
                  "githubactions.yml", "https://github.com/dockercompose", "GitHubActions",
                  "GitHubActionswo", "GitHubActionswo..", "GitHubActionsnote", "GitHubActionsnotion",
                  "GitHubActionswoqzx", "GitHubActionsWotsukau", "GitHubActionswotsukau()",
                  "GitHubActionswotsukau.yml", "src/GitHubActions.swift", "https://github.com/GitHubActionswotsukau"])
func englishVocabularyKeepsLiteralInput(keys: String) {
    #expect(Engine().candidates(keys).first?.text == keys)
}

@Test func englishVocabularyCompletion() {
    #expect(Engine().completion("gemfi") == "Gemfile")
    #expect(Engine().completion("pyt") == "Python")
    #expect(Engine().completion("pyto") == "PyTorch")
    #expect(Engine().completion("gith") == "GitHub")
    #expect(Engine().completion("docker") == "Dockerfile")
    #expect(Engine().completion("ruby") == "RubyGems")
    #expect(Engine().completion("nod") == "Node")
}

@Test(arguments: [
    ("kyouha", "今日は"),
    ("ashitanoasa", "明日の朝"),
    ("sushiwotaberu", "寿司を食べる"),
    ("ui", "うい"),
    ("mise", "みせ"),
    ("deno", "での"),
    ("hanami", "はなみ"),
    ("ime", "いめ"),
    ("ime-ji", "いめーじ"),
    ("imewo", "いめを"),
    ("jira", "じら"),
    ("jirai", "じらい"),
    ("kujiranoniku", "くじらのにく"),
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
