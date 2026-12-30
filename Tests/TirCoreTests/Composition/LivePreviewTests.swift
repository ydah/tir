import Foundation
import Testing
import TirCore

func previewEngine(_ rows: String, connections: String = "1\n0\n", userWords: String? = nil,
                   romaji: String? = nil) throws -> Engine {
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try rows.write(to: directory.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try connections.write(to: directory.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try romaji?.write(to: directory.appending(path: "romanji-hiragana.tsv"), atomically: true, encoding: .utf8)
    let dictionary = directory.appending(path: "dictionary.bin")
    try Engine.buildDictionary(from: directory, to: dictionary)
    let userDictionary = directory.appending(path: "user.tsv")
    try userWords?.write(to: userDictionary, atomically: true, encoding: .utf8)
    return try Engine(dictionary: dictionary, userDictionary: userWords == nil ? nil : userDictionary)
}

@Test func livePreviewKeepsUnfinishedWordsEditable() throws {
    let engine = try previewEngine("""
    こ	0	0	300	こ
    こーひー	0	0	300	コーヒー
    ひ	0	0	300	火
    ー	0	0	100	ー
    しょ	0	0	300	書
    しょち	0	0	300	処置
    ち	0	0	300	千
    し	0	0	300	し
    しま	0	0	300	島
    まし	0	0	200	まし
    た	0	0	300	た
    で	0	0	300	で
    でこ	0	0	300	デコ
    み	0	0	300	見
    てょ	0	0	300	てょ
    を	0	0	300	を
    つかう	0	0	300	使う
    ぉ	0	0	300	ぉ
    か	0	0	300	か
    ほ	0	0	300	歩
    よむ	0	0	300	読む
    うご	0	0	300	ウゴ
    うごく	0	0	300	動く
    えき	0	0	100	駅
    えき	0	1	100	液
    のち	1	0	100	後
    の	0	0	100	の
    ちか	0	0	100	地下
    ちかく	0	0	100	近く
    に	0	0	100	に
    すむ	0	0	100	住む
    しん	0	0	100	新
    しんちょ	0	0	100	新著
    しんちょう	0	0	100	身長
    しんちょう	0	1	200	慎重
    に	1	1	100	に
    うん	0	0	100	生ん
    うんてん	2	0	100	運転
    て	0	0	100	て
    ね	0	0	100	ね
    じっか	0	0	100	実家
    き	0	0	500	木
    せ	0	0	500	背
    きせい	0	0	100	規制
    きせい	0	0	400	帰省
    する	0	0	100	する
    かお	0	1	100	顔
    を	1	1	100	を
    あげ	0	0	100	あげ
    あげ	2	0	200	上げ
    ま	0	0	100	ま
    ます	0	0	100	ます
    """, connections: "3\n0\n500\n1500\n500\n0\n0\n0\n0\n0\n")

    for (input, expected) in [
        ("ko-hi-", "コーヒー"),
        ("shochishimashita", "処置しました"),
        ("gitdecommit", "gitでcommit"),
        ("pythonwotsukau", "Pythonを使う"),
        ("Gemfile.lockwoyomu", "Gemfile.lockを読む"),
        ("localhostdeugoku", "localhostで動く"),
        ("shinchouniuntenshitene", "慎重に運転してね"),
        ("kaowoagemasu", "顔を上げます"),
        ("jikkanikiseisuru", "実家に帰省する"),
        ("kiseisuru", "規制する"),
    ] {
        var session = Composition(engine: engine, live: true)
        for key in input { #expect(session.handle(.text(String(key))) == "") }
        #expect(session.marked == expected, "\(input)")
        #expect(session.handle(.enter) == expected, "\(input)")
    }

    for repeatPreview in [false, true] {
        var session = Composition(engine: engine, live: true)
        for key in "ekinochik" { session.handle(.text(String(key))) }
        if repeatPreview { session.offer(engine.candidates(session.raw), generation: session.generation) }
        for key in "akunisumu" { session.handle(.text(String(key))) }
        #expect(session.marked == "駅の近くに住む")
        #expect(session.handle(.enter) == "駅の近くに住む")
    }

    var session = Composition(engine: engine, live: true)
    let unfinished = String(repeating: "k", count: 65)
    for key in unfinished { #expect(session.handle(.text(String(key))) == "") }
    #expect(session.raw == unfinished)

    session.reset()
    let stable = String(repeating: "ko-hi-", count: 20)
    let committed = stable.compactMap { session.handle(.text(String($0))) }.joined()
    #expect(!committed.isEmpty)
    #expect(!session.raw.isEmpty)
    #expect(session.handle(.space) == "")
    #expect(committed + (session.handle(.enter) ?? "") == String(repeating: "コーヒー", count: 20))
}

@Test(arguments: [false, true], [false, true])
func livePreviewKeepsEmailAddressesLiteral(eager: Bool, autoCommit: Bool) throws {
    let engine = try previewEngine("やまだ\t0\t0\t100\t山田\n")
    for (address, idleSearch) in [
        ("yamada+tag@example.com", false),
        ("yamada@example.com", false),
        ("yamada-san@example.org", true),
        ("yamada.tag+test@department-123.research-and-development.example.co.jp", true),
    ] {
        #expect(engine.candidates(address).first?.text == address)
        var session = Composition(engine: engine, live: true, autoCommit: autoCommit, eagerPreviewCandidates: eager)
        for key in address {
            let previous = session.marked
            #expect(session.handle(.text(String(key))) == "")
            if key == "@" {
                #expect(session.marked == session.raw)
                var erased = session
                #expect(erased.handle(.backspace) == "")
                #expect(erased.marked == previous)
            }
            if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }
        }
        #expect(session.marked == address, "\(address)")
        var entered = session
        #expect(entered.handle(.enter) == address, "\(address)")
        #expect(session.handle(.space) == address + " ", "\(address)")
    }

    for (input, expected) in [
        ("yamada,hello(@foo)", "山田、hello(@foo)"),
        ("yamada,yamada+tag@example.com", "山田、yamada+tag@example.com"),
        ("田中、yamada+tag@example.com", "田中、yamada+tag@example.com"),
    ] {
        var japanese = Composition(engine: engine, live: true, autoCommit: autoCommit, eagerPreviewCandidates: eager)
        for key in input { #expect(japanese.handle(.text(String(key))) == "") }
        #expect(japanese.marked == expected)
        var entered = japanese
        #expect(entered.handle(.enter) == expected)
        #expect(japanese.handle(.space) == "")
        #expect(japanese.handle(.enter) == expected)
    }
}

@Test(arguments: [false, true], [false, true])
func deletingAddressAtRestoresThePreviousPreview(eager: Bool, idleSearch: Bool) throws {
    let engine = try previewEngine("""
    かいぎ	0	0	100	会議
    たろ	0	0	100	太郎
    こんにちは	0	0	100	こんにちは
    """)
    for (local, marked) in [
        ("kaigi.taro_id", idleSearch ? "会議。taro_id" : "会議.taro_id"),
        ("konnichiha.hello_there", "こんにちは.hello_there"),
    ] {
        var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: eager)
        for key in local {
            #expect(session.handle(.text(String(key))) == "")
            if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }
        }
        #expect(session.marked == marked)
        #expect(session.handle(.text("@")) == "")
        #expect(session.marked == local + "@")
        if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }

        var protected = session
        #expect(protected.discardPersonalization() == true)
        #expect(protected.handle(.backspace) == "")
        #expect(protected.marked == local)

        var extended = session
        #expect(extended.handle(.text("x")) == "")
        #expect(extended.marked == local + "@x")
        #expect(extended.handle(.backspace) == "")
        #expect(extended.marked == local + "@")
        #expect(extended.handle(.backspace) == "")
        #expect(extended.marked == marked)

        #expect(session.handle(.backspace) == "")
        #expect(session.raw == local)
        #expect(session.marked == marked)
        #expect(session.handle(.text("@")) == "")
        #expect(session.marked == local + "@")
    }
}

@Test(arguments: [false, true], [false, true])
func livePreviewKeepsEnglishWordsEditable(eager: Bool, idleSearch: Bool) throws {
    let engine = try previewEngine("""
    え\t0\t0\t100\t得
    いん\t0\t0\t100\t印
    び\t0\t0\t100\t日
    あった\t0\t0\t100\t合った
    めん\t0\t0\t100\t面
    こん\t0\t0\t100\t今
    えん\t0\t0\t100\t円
    せ\t0\t0\t100\t背
    を\t0\t0\t100\tを
    よむ\t0\t0\t100\t読む
    """)
    for (input, name) in [("Elixir", "Elixir"), ("IntelliJ", "IntelliJ"), ("bitbucket", "Bitbucket"),
                          ("attachment", "attachment"), ("Confluence", "Confluence")] {
        var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: eager)
        for key in input {
            #expect(session.handle(.text(String(key))) == "")
            if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }
        }
        #expect(session.marked == name, "\(input)")
        var bare = session
        #expect(bare.handle(.space) == name + " ", "\(input)")
        for key in "woyomu" { #expect(session.handle(.text(String(key))) == "") }
        #expect(session.marked == name + "を読む", "\(input)")
        var literal = session
        literal.handle(.function(10))
        #expect(literal.handle(.enter) == input + "woyomu")
        #expect(session.handle(.space) == "")
        #expect(session.handle(.enter) == name + "を読む", "\(input)")
    }
}

@Test(arguments: [false, true], [false, true])
func livePreviewRevisesJapaneseForAnAmbiguousProductName(eager: Bool, idleSearch: Bool) throws {
    let engine = try previewEngine("""
    い	0	0	1500	位
    め	0	0	1500	目
    を	0	0	100	を
    つ	0	0	100	津
    つかう	0	0	300	使う
    いめーじ	0	0	300	イメージ
    """)
    for (keys, expected) in [
        ("imewotsukau", "IMEを使う"),
        ("ime-ji", "イメージ"),
        ("imewotsukau.imewotsukau.", "IMEを使う。IMEを使う。"),
        ("intellijideawotsukau。intellijideawotsukau", "IntelliJ IDEAを使う。IntelliJ IDEAを使う"),
    ] {
        #expect(engine.candidates(keys).first?.text == expected)
        var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: eager)
        for key in keys {
            #expect(session.handle(.text(String(key))) == "")
            if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }
        }
        #expect(session.marked == expected)
        var literal = session
        literal.handle(.function(10))
        #expect(literal.handle(.enter) == keys)
        #expect(session.handle(.space) == "")
        #expect(session.handle(.enter) == expected)
    }

    var learned = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: eager)
    learned.preferences["me"] = ["目": 100]
    for key in "imewotsukau" {
        #expect(learned.handle(.text(String(key))) == "")
        if idleSearch { learned.offer(engine.candidates(learned.raw), generation: learned.generation) }
    }
    #expect(learned.marked == "位目を使う")
}

@Test(arguments: [2, 13], [false, true])
func livePreviewKeepsRepeatedProductNamesEditable(repetitions: Int, eager: Bool) throws {
    let engine = Engine()
    let input = String(repeating: "dockercomposewotsukau", count: repetitions)
    let expected = String(repeating: "Docker Composeを使う", count: repetitions)
    var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: eager)
    var committed = ""
    for key in input {
        let result = session.handle(.text(String(key)))
        let prefix = try #require(result)
        committed += prefix
        if !prefix.isEmpty { session.context = String(prefix.suffix(48)) }
        session.offer(engine.candidates(session.raw, context: session.context, limit: Composition.searchLimit),
                      generation: session.generation)
    }

    #expect(committed.isEmpty == (repetitions == 2))
    #expect(committed + session.marked == expected)
    var direct = session
    #expect(committed + (direct.handle(.enter) ?? "") == expected)
    var literal = session
    #expect(input.hasSuffix(session.raw))
    literal.handle(.function(10))
    #expect(literal.handle(.enter) == session.raw)
    #expect(session.handle(.space) == "")
    #expect(session.choices.first.map { committed + $0 } == expected)
    #expect(committed + (session.handle(.enter) ?? "") == expected)
}

@Test func livePreviewKeepsTheParticleAfterEnglishEditable() throws {
    let engine = try previewEngine("""
    で\t0\t0\t100\tで
    で\t0\t1\t150\t出
    た\t1\t0\t100\tた
    ちあ\t1\t0\t100\tチア
    たちあげ\t0\t0\t100\t立ち上げ
    たちあげる\t0\t0\t100\t立ち上げる
    """, connections: "2\n0\n500\n1000\n0\n")

    let input = "dockercomposedetachiageru"
    let expected = "Docker Composeで立ち上げる"
    #expect(engine.candidates(input).first?.text == expected)
    var session = Composition(engine: engine, live: true)
    for key in input { #expect(session.handle(.text(String(key))) == "") }
    #expect(session.marked == expected)
    #expect(session.handle(.enter) == expected)
}

@Test func automaticCommitKeepsAProvisionalPrefixEditable() throws {
    let engine = try previewEngine("""
    きのう\t0\t0\t100\t機能
    きのう\t0\t0\t200\t昨日
    は\t0\t0\t100\tは
    かいしゃ\t0\t0\t100\t会社
    の\t0\t0\t100\tの
    かいぎ\t0\t0\t100\t会議
    で\t0\t0\t100\tで
    あたらしい\t0\t0\t100\t新しい
    ぷろじぇくと\t0\t0\t100\tプロジェクト
    について\t0\t0\t100\tについて
    はなしあい\t0\t0\t100\t話し合い
    ました\t0\t0\t100\tました
    """)

    let input = "kinouhakaisyanokaigideatarashiipurojekutonitsuitehanashiaimashita"
    var session = Composition(engine: engine, live: true)
    let committed = input.compactMap { session.handle(.text(String($0))) }.joined()
    #expect(committed.isEmpty)
    #expect(session.raw == input)
    let expected = try #require(engine.candidates(input).first?.text)
    #expect(expected.hasPrefix("昨日"))
    #expect(session.handle(.space) == "")
    #expect(session.handle(.enter) == expected)
}

@Test func automaticCommitRespectsAnExplicitKanaChoice() throws {
    let keys = String(repeating: "neko", count: 16)
    let kana = String(repeating: "ねこ", count: 16)
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    try "\(kana)\t\(kana)\n".write(to: file, atomically: true, encoding: .utf8)
    var saved = Composition(engine: Engine(), live: true)
    saved.preferences = [keys: [kana: 1]]
    let registered = try Composition(engine: Engine(dictionary: nil, userDictionary: file), live: true)
    for var session in [saved, registered] {
        for key in keys { #expect(session.handle(.text(String(key))) == "") }
        #expect(session.marked == kana)
        var direct = session
        #expect(direct.handle(.enter) == kana)
        #expect(session.handle(.space) == "")
        #expect(session.handle(.enter) == kana)
    }
}

@Test(arguments: [false, true], [false, true])
func automaticCommitKeepsARegisteredWholeCandidateEditable(idleSearch: Bool, reranked: Bool) throws {
    let prefix = String(repeating: "あ", count: 59)
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    try "\(prefix)\t旧文\nか\t甲\nき\t乙\nかき\t柿\n\(prefix)かきん\t新しい登録文\n".write(to: file, atomically: true, encoding: .utf8)
    let engine = try Engine(dictionary: nil, userDictionary: file)
    let input = String(repeating: "a", count: 59) + "kaki"
    var session = Composition(engine: engine, live: true)
    for key in input { #expect(session.handle(.text(String(key))) == "") }
    #expect(session.marked == "旧文甲乙")
    if reranked {
        let alternate = try #require(session.candidates.first { $0.text == "旧文柿" })
        session.offer([alternate], generation: session.generation, rerankingPreview: true)
        #expect(session.marked == "旧文柿")
    }
    if idleSearch { session.offer(engine.candidates(input), generation: session.generation) }

    #expect(session.handle(.text("n")) == "")
    #expect(session.raw == input + "n")
    #expect(session.marked == "新しい登録文")
    var direct = session
    #expect(direct.handle(.enter) == "新しい登録文")
    #expect(session.handle(.space) == "")
    #expect(session.handle(.enter) == "新しい登録文")
}

@Test(arguments: [false, true])
func livePreviewKeepsUnfinishedKanaMoraEditable(idleSearch: Bool) throws {
    let engine = try previewEngine("""
    せんご\t0\t0\t100\t戦後
    は\t0\t0\t100\tは
    はだか\t0\t0\t100\t裸
    だか\t0\t0\t100\t高
    だかい\t0\t0\t10\t高い
    はだかいっかん\t0\t0\t100\t裸一貫
    いっか\t0\t0\t100\t一家
    いっかん\t0\t0\t100\t一貫
    い\t0\t0\t100\tい
    か\t0\t0\t100\t化
    から\t0\t0\t100\tから
    つなみ\t0\t0\t100\t津波
    けい\t0\t0\t100\t系
    けいほ\t0\t0\t100\tけいほ
    けいほう\t0\t0\t100\t警報
    けいほう\t0\t0\t200\t刑法
    の\t0\t0\t100\tの
    かい\t0\t0\t100\t海
    かいせ\t0\t0\t100\t貝瀬
    かいせつ\t0\t0\t100\t解説
    し\t0\t0\t100\tし
    しょ\t0\t0\t100\t書
    """)

    for (input, expected) in [
        ("センゴハダカイッカンカラ", "戦後裸一貫から"),
        ("せんごはだかいっかんから", "戦後裸一貫から"),
        ("sengohadakaikkankara", "戦後裸一貫から"),
        ("けいほうのかいせつしょ", "刑法の解説書"),
        ("つなみけいほうのかいせつしょ", "津波警報の解説書"),
    ] {
        #expect(engine.candidates(input).first?.text == expected, "\(input)")
        var session = Composition(engine: engine, live: true)
        for key in input {
            #expect(session.handle(.text(String(key))) == "")
            if idleSearch, "しっッ".contains(key) {
                session.offer(engine.candidates(session.raw), generation: session.generation)
            }
        }
        #expect(session.marked == expected, "\(input)")
        #expect(session.handle(.enter) == expected, "\(input)")
    }
}

@Test(arguments: [false, true])
func livePreviewKeepsAContractedKanaPairEditable(idleSearch: Bool) throws {
    let engine = try previewEngine("""
    た\t0\t0\t100\tた
    ん\t0\t0\t100\tん
    じ\t0\t0\t100\tじ
    ょ\t0\t0\t100\tょ
    じょう\t0\t0\t100\t条
    じょうび\t0\t0\t100\t常備
    たんじょう\t0\t0\t100\t誕生
    たんじょうび\t0\t0\t100\t誕生日
    おめでとう\t0\t0\t100\tおめでとう
    """)

    for input in ["たんじょうびおめでとう", "タンジョウビオメデトウ"] {
        var session = Composition(engine: engine, live: true)
        for key in input {
            #expect(session.handle(.text(String(key))) == "")
            if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }
        }
        #expect(session.marked == "誕生日おめでとう", "\(input)")
        #expect(session.handle(.enter) == "誕生日おめでとう", "\(input)")
    }
}

@Test(arguments: [false, true])
func livePreviewKeepsTheVoicedPastTenseEditable(idleSearch: Bool) throws {
    let engine = try previewEngine("""
    ようじ\t0\t0\t300\t幼児
    ようじ\t0\t0\t500\t用事
    が\t0\t0\t100\tが
    すん\t0\t0\t300\t住ん
    すん\t0\t0\t500\t済ん
    すむ\t0\t0\t300\t住む
    すむ\t0\t0\t500\t済む
    すんだい\t0\t0\t300\t駿台
    だ\t0\t0\t100\tだ
    いえ\t0\t0\t100\t家
    ほん\t0\t0\t100\t本
    おちゃ\t0\t0\t100\tお茶
    のん\t0\t0\t100\t飲ん
    よん\t0\t0\t100\t読ん
    を\t0\t0\t100\tを
    ひと\t0\t0\t100\t人
    これ\t0\t0\t100\tこれ
    は\t0\t0\t100\tは
    うどん\t0\t0\t100\tうどん
    """)

    for (input, expected) in [
        ("youjigasunda", "用事が済んだ"),
        ("youjigasumu", "用事が済む"),
        ("youjigasundaie", "幼児が住んだ家"),
        ("ようじがすんだいえ", "幼児が住んだ家"),
        ("ochawonondahito", "お茶を飲んだ人"),
        ("ほんをよんだひと", "本を読んだ人"),
        ("korehaudonda", "これはうどんだ"),
        ("これはほんだ", "これは本だ"),
    ] {
        for live in [false, true] {
            var session = Composition(engine: engine, live: live)
            for key in input {
                #expect(session.handle(.text(String(key))) == "")
                if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }
            }
            #expect(session.raw == input)
            if live {
                #expect(session.marked == expected, "\(input)")
                var direct = session
                #expect(direct.handle(.enter) == expected, "\(input)")
            }
            #expect(session.handle(.space) == "")
            #expect(session.handle(.enter) == expected, "\(input), live \(live)")
        }
    }
}

@Test func livePreviewUsesWrittenFacilityAsContextForOpening() throws {
    let engine = try previewEngine("""
    としょ\t0\t0\t100\t図書
    しょか\t0\t0\t100\t初夏
    としょかん\t0\t0\t100\t図書館
    ぎゃ\t0\t0\t100\tぎゃ
    ぎゃら\t0\t0\t100\tギャラ
    ぎゃらり\t0\t0\t100\tぎゃらり
    ぎゃらりー\t0\t0\t100\tギャラリー
    の\t0\t0\t100\tの
    かいかん\t0\t0\t300\t開館
    かいかん\t0\t0\t100\t会館
    かい\t0\t0\t100\t回
    かんじ\t0\t0\t100\t感じ
    じ\t0\t0\t100\t時
    か\t0\t0\t100\t化
    じかん\t0\t0\t100\t時間
    """)

    for (input, expected) in [
        ("としょかんのかいかんじかん", "図書館の開館時間"),
        ("toshokannokaikanjikan", "図書館の開館時間"),
        ("ギャラリーノカイカンジカン", "ギャラリーの開館時間"),
        ("かいかんのじかん", "会館の時間"),
    ] {
        #expect(engine.candidates(input).first?.text == expected, "\(input)")
        var session = Composition(engine: engine, live: true)
        for key in input { #expect(session.handle(.text(String(key))) == "") }
        #expect(session.marked == expected, "\(input)")
        #expect(session.handle(.enter) == expected, "\(input)")
    }
}

@Test(arguments: [false, true])
func livePreviewKeepsTwoPartsOfAnUnfinishedWordEditable(idleSearch: Bool) throws {
    let engine = try previewEngine("""
    つなみ\t0\t0\t100\t津波
    つなみけいほう\t0\t0\t100\t津波警報
    けい\t0\t0\t100\t系
    ほ\t0\t0\t100\t歩
    けいほう\t0\t0\t100\t警報
    けいほう\t0\t0\t200\t刑法
    の\t0\t0\t100\tの
    じゅ\t0\t0\t100\t樹
    ぎょ\t0\t0\t100\t魚
    じゅぎょう\t0\t0\t100\t授業
    """)

    for (input, expected) in [
        ("けいほうのじゅぎょう", "刑法の授業"),
        ("keihounojugyou", "刑法の授業"),
        ("ケイホウノジュギョウ", "刑法の授業"),
        ("つなみけいほうのじゅぎょう", "津波警報の授業"),
    ] {
        #expect(engine.candidates(input).first?.text == expected, "\(input)")
        var session = Composition(engine: engine, live: true)
        for key in input.dropLast() {
            #expect(session.handle(.text(String(key))) == "")
            if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }
        }
        #expect(session.marked.hasSuffix("警報の樹魚"), "\(input)")
        #expect(session.handle(.text(String(try #require(input.last)))) == "")
        if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }
        #expect(session.raw == input)
        #expect(session.marked == expected, "\(input)")
        #expect(session.handle(.enter) == expected, "\(input)")
    }
}

@Test(arguments: [false, true])
func livePreviewKeepsAnIncompleteCompoundEditable(idleSearch: Bool) throws {
    let engine = try previewEngine("""
    しょ\t0\t0\t100\tしょ
    う\t0\t0\t100\tう
    がっ\t0\t0\t100\tがっ
    がっこう\t0\t0\t100\t学校
    こ\t0\t0\t100\tこ
    しょうが\t0\t0\t100\t生姜
    っこ\t0\t0\t100\tっ子
    しょうがっこう\t0\t0\t100\t小学校
    """)
    for (input, expected) in [
        ("shougakkou", "小学校"),
        ("しょうがっこう", "小学校"),
        ("ショウガッコウ", "小学校"),
    ] {
        #expect(engine.candidates(input).first?.text == expected, "\(input)")
        var session = Composition(engine: engine, live: true)
        for key in input {
            #expect(session.handle(.text(String(key))) == "")
            if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }
        }
        #expect(session.raw == input)
        #expect(session.marked == expected, "\(input)")
        #expect(session.handle(.enter) == expected, "\(input)")
    }
}

@Test(arguments: [false, true])
func idlePreviewKeepsTheEstablishedReadingBeforeACompleteMora(prefersOffer: Bool) throws {
    let engine = try previewEngine("""
    しけん\t0\t0\t100\t試験
    を\t0\t0\t100\tを
    うけ\t0\t0\t100\t受け
    ます\t0\t0\t100\tます
    きしょう\t0\t0\t100\t気象
    よ\t0\t0\t100\t四
    ほ\t0\t0\t100\t歩
    よほう\t0\t0\t100\t予報
    よほうし\t0\t0\t100\t予報士
    """)
    for (prefix, tail) in [("しけんをうけます", "きしょうよほうし"), ("シケンヲウケマス", "キショウヨホウシ")] {
        var session = Composition(engine: engine, live: true)
        for key in prefix + tail.dropLast(2) {
            #expect(session.handle(.text(String(key))) == "")
        }
        #expect(session.marked == "試験を受けます気象四歩")
        let current = try #require(session.candidates.first)
        let preferredSegment = Segment(raw: String(tail.dropFirst().prefix(4)), text: "賞与")
        let alternate = Candidate(segments: current.segments.dropLast(3) + [
            Segment(raw: String(tail.prefix(1)), text: "生"),
            preferredSegment,
            Segment(raw: String(tail.dropLast(2).suffix(1)), text: "補"),
        ], cost: current.cost - 1)
        if prefersOffer { session.preferences = [preferredSegment.raw: [preferredSegment.text: 200]] }
        session.offer([alternate, current], generation: session.generation)
        if prefersOffer {
            #expect(session.marked == "試験を受けます生賞与補")
            continue
        }
        #expect(session.marked == "試験を受けます気象四歩")
        for key in tail.suffix(2) {
            #expect(session.handle(.text(String(key))) == "")
        }
        #expect(session.handle(.enter) == "試験を受けます気象予報士")
    }
}

@Test func idlePreviewCanSplitAnEstablishedWord() throws {
    let engine = try previewEngine("""
    かれー\t0\t0\t100\tカレー
    に\t0\t0\t100\tに
    しよう\t0\t0\t100\t使用
    """)
    var session = Composition(engine: engine, live: true)
    for key in "かれーにしよう" {
        #expect(session.handle(.text(String(key))) == "")
    }
    #expect(session.marked == "カレーに使用")
    let current = try #require(session.candidates.first)
    let split = Candidate(segments: current.segments.dropLast() + [
        Segment(raw: "しよ", text: "しよ"),
        Segment(raw: "う", text: "う"),
    ], cost: current.cost - 1)
    session.offer([split, current], generation: session.generation)
    #expect(session.handle(.enter) == "カレーにしよう")
}

@Test(arguments: [false, true])
func livePreviewKeepsDoubledNasalWordsEditable(idleSearch: Bool) throws {
    let engine = try previewEngine("""
    い\t0\t0\t100\tい
    ね\t0\t0\t100\tね
    ねん\t0\t0\t100\tねん
    いんねん\t0\t0\t100\t因縁
    き\t0\t0\t100\tき
    ぬ\t0\t0\t100\tぬ
    きんうん\t0\t0\t100\t金運
    おん\t0\t0\t580\t音
    おんな\t0\t0\t4073\t女
    おんなのこ\t0\t0\t100\t女の子
    な\t0\t0\t100\tな
    の\t0\t0\t100\tの
    こ\t0\t0\t100\t子
    """, userWords: "てすと\t試験登録\n")
    for (input, expected) in [("innen", "因縁"), ("onnanoko", "女の子"), ("kinnun", "金運")] {
        #expect(engine.candidates(input).first?.text == expected, "\(input)")
        var session = Composition(engine: engine, live: true)
        session.preferences = ["tesuto": ["試験登録": 800]]
        for key in input {
            #expect(session.handle(.text(String(key))) == "")
            if idleSearch {
                session.offer(engine.candidates(session.raw), generation: session.generation)
            }
        }
        #expect(session.raw == input)
        #expect(session.marked == expected, "\(input)")
        #expect(session.handle(.enter) == expected, "\(input)")
    }
}

@Test(arguments: [false, true])
func livePreviewKeepsRegisteredNasalPrefixAndLaterChoice(idleSearch: Bool) throws {
    let engine = try previewEngine("""
    ね\t0\t0\t100\tね
    ねん\t0\t0\t100\tねん
    いんねん\t0\t0\t100\t因縁
    いんねん\t0\t0\t150\tいんねん
    """, userWords: "い\t伊\n")
    var session = Composition(engine: engine, live: true)
    session.sessionLearning = true
    func typeWord() {
        for key in "innen" {
            #expect(session.handle(.text(String(key))) == "")
            if idleSearch {
                session.offer(engine.candidates(session.raw), generation: session.generation)
            }
        }
    }
    typeWord()
    #expect(session.marked == "伊んねん")
    #expect(session.handle(.space) == "")
    let choice = try #require(session.choices.firstIndex(of: "いんねん"))
    #expect(choice > 0)
    for _ in 0..<choice { session.handle(.down) }
    #expect(session.handle(.enter) == "いんねん")
    typeWord()
    #expect(session.handle(.enter) == "いんねん")
}

@Test(arguments: [false, true])
func livePreviewConnectsAVerbToItsPrecedingParticle(eager: Bool) throws {
    let engine = try previewEngine("""
    ほ\t0\t0\t500\t穂
    ほん\t0\t0\t100\t本
    を\t0\t1\t100\tを
    よ\t0\t0\t500\t世
    よん\t1\t0\t100\t読ん
    よん\t0\t0\t100\t詠ん
    で\t0\t0\t100\tで
    き\t0\t0\t100\tき
    た\t0\t0\t100\tた
    きた\t0\t0\t100\tきた
    """, connections: "2\n0\n3000\n500\n0\n")
    var session = Composition(engine: engine, live: true, autoCommit: false, eagerPreviewCandidates: eager)
    let input = "honwoyondekita"
    #expect(engine.candidates(input).first?.text == "本を読んできた")
    for key in input { #expect(session.handle(.text(String(key))) == "") }
    #expect(session.marked == "本を読んできた")
    #expect(session.candidates.first?.text == session.marked)
    #expect(session.handle(.enter) == "本を読んできた")
}

@Test(arguments: [false, true])
func livePreviewConnectsThePastTenseToItsFollowingParticle(eager: Bool) throws {
    let engine = try previewEngine("""
    やすみ\t0\t0\t100\t休み
    だっ\t0\t1\t100\tだっ
    た\t1\t1\t100\tた
    た\t1\t2\t100\tた
    か\t0\t0\t100\tか
    から\t2\t1\t100\tから
    だ\t1\t0\t100\tだ
    からだ\t0\t0\t400\t体
    が\t0\t0\t100\tが
    """, connections: "3\n0\n500\n500\n500\n0\n0\n500\n0\n0\n")
    for (input, expected) in [
        ("dattakarada", "だったからだ"),
        ("yasumidattakarada", "休みだったからだ"),
        ("karada", "体"),
        ("karadaga", "体が"),
    ] {
        var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: eager)
        #expect(engine.candidates(input).first?.text == expected)
        for key in input { #expect(session.handle(.text(String(key))) == "") }
        #expect(session.marked == expected)
        #expect(session.candidates.first?.text == expected)
        #expect(session.handle(.enter) == expected)
    }
}

@Test(arguments: [("あ", "", ""), ("が", "。", "。"), ("か\u{3099}", ".", "。")], [false, true])
func openingLiveChoicesKeepsTheDictionaryWordWrittenInKana(
    spelling: (start: String, punctuation: String, readingPunctuation: String), idleSearch: Bool
) throws {
    let input = spelling.start + "ったかい" + spelling.punctuation
    let reading = spelling.start + "ったかい" + spelling.readingPunctuation
    let preview = spelling.start + "っ高い" + spelling.readingPunctuation
    let engine = try previewEngine("""
    \(spelling.start)\t0\t0\t300\t\(spelling.start)
    \(spelling.start)っ\t0\t0\t300\t\(spelling.start)っ
    た\t0\t0\t300\tた
    か\t0\t0\t300\tか
    たかい\t0\t0\t300\t高い
    \(reading)\t0\t0\t100\t\(input)
    """)
    for key in [Key.space, .up, .down] {
        var session = Composition(engine: engine, live: true, autoCommit: false)
        for character in input { #expect(session.handle(.text(String(character))) == "") }
        #expect(session.marked == preview)
        if idleSearch { session.offer(engine.candidates(input, limit: 1), generation: session.generation) }

        #expect(session.handle(key) == "")
        #expect(session.choices.first == input)
        #expect(session.choices.prefix(Composition.pageSize).contains(preview))
        #expect(session.handle(.enter) == input)
    }
}

@Test(arguments: [false, true])
func openingLiveChoicesKeepsThePreviewWhenLiteralKanaIsAFallback(registered: Bool) throws {
    let input = "あったかい", preview = "あっ高い"
    let engine = try previewEngine("""
    あ\t0\t0\t300\tあ
    あっ\t0\t0\t300\tあっ
    た\t0\t0\t300\tた
    か\t0\t0\t300\tか
    たかい\t0\t0\t24500\t高い
    あったかい\t0\t0\t60000\tあったかい
    """, connections: "1\n10000\n", userWords: registered ? "\(input)\t\(input)\n" : nil)
    var session = Composition(engine: engine, live: true, autoCommit: false)
    for character in input { #expect(session.handle(.text(String(character))) == "") }
    #expect(session.marked == (registered ? input : preview))
    #expect(engine.candidates(input).first?.text == input)
    #expect(session.handle(.space) == "")
    #expect(session.choices.first == (registered ? input : preview))
}

@Test(arguments: ["?!", "？！"], [false, true])
func livePreviewKeepsAContextualWordAcrossQuestionAndExclamationMarks(marks: String, eager: Bool) throws {
    let engine = try previewEngine("""
    の\t0\t0\t500\tの
    かた\t0\t0\t500\t方
    かた\t0\t0\t2000\t型
    よむ\t0\t0\t500\t読む
    """)
    let expected = "Swiftの型" + marks
    var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: eager)
    for key in "swiftnokata" + marks {
        #expect(session.handle(.text(String(key))) == "")
    }
    #expect(session.marked == expected)
    var entered = session
    #expect(entered.handle(.enter) == expected)
    var converted = session
    #expect(converted.handle(.space) == "")
    #expect(converted.handle(.enter) == expected)
    for key in "yomu" { #expect(session.handle(.text(String(key))) == "") }
    #expect(session.handle(.enter) == expected + "読む")

    session.context = "Swiftの"
    for key in "kata" + marks { #expect(session.handle(.text(String(key))) == "") }
    #expect(session.handle(.enter) == "型" + marks)

    session.preferences = ["kata": ["方": 800]]
    for key in "kata" + marks { #expect(session.handle(.text(String(key))) == "") }
    #expect(session.handle(.enter) == "方" + marks)
}

@Test func longRunsOfFullwidthMarksStillCommitInChunks() throws {
    let engine = try previewEngine("かた\t0\t0\t500\t型\n")
    let marks = String(repeating: "？！", count: 160)
    for (input, expected) in [(marks, marks), ("kata" + marks, "型" + marks)] {
        var session = Composition(engine: engine, live: true)
        let prefix = input.compactMap { session.handle(.text(String($0))) }.joined()
        #expect(!prefix.isEmpty)
        #expect(prefix + (session.handle(.enter) ?? "") == expected)
    }
}
