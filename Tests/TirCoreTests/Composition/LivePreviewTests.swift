import Foundation
import Testing
import TirCore

@Test func livePreviewKeepsUnfinishedWordsEditable() throws {
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try """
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
    """.write(to: directory.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "3\n0\n500\n1500\n500\n0\n0\n0\n0\n0\n".write(to: directory.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    let dictionary = directory.appending(path: "dictionary.bin")
    try Engine.buildDictionary(from: directory, to: dictionary)
    let engine = try Engine(dictionary: dictionary, userDictionary: nil)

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

@Test func livePreviewKeepsTheParticleAfterEnglishEditable() throws {
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try """
    で\t0\t0\t100\tで
    で\t0\t1\t150\t出
    た\t1\t0\t100\tた
    ちあ\t1\t0\t100\tチア
    たちあげ\t0\t0\t100\t立ち上げ
    たちあげる\t0\t0\t100\t立ち上げる
    """.write(to: directory.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "2\n0\n500\n1000\n0\n".write(to: directory.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    let dictionary = directory.appending(path: "dictionary.bin")
    try Engine.buildDictionary(from: directory, to: dictionary)
    let engine = try Engine(dictionary: dictionary, userDictionary: nil)

    let input = "dockercomposedetachiageru"
    let expected = "Docker Composeで立ち上げる"
    #expect(engine.candidates(input).first?.text == expected)
    var session = Composition(engine: engine, live: true)
    for key in input { #expect(session.handle(.text(String(key))) == "") }
    #expect(session.marked == expected)
    #expect(session.handle(.enter) == expected)
}

@Test func automaticCommitKeepsAProvisionalPrefixEditable() throws {
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try """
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
    """.write(to: directory.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: directory.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    let dictionary = directory.appending(path: "dictionary.bin")
    try Engine.buildDictionary(from: directory, to: dictionary)
    let engine = try Engine(dictionary: dictionary, userDictionary: nil)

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
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try """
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
    """.write(to: directory.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: directory.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    let dictionary = directory.appending(path: "dictionary.bin")
    try Engine.buildDictionary(from: directory, to: dictionary)
    let engine = try Engine(dictionary: dictionary, userDictionary: nil)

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
func livePreviewKeepsTheVoicedPastTenseEditable(idleSearch: Bool) throws {
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try """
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
    """.write(to: directory.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: directory.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    let dictionary = directory.appending(path: "dictionary.bin")
    try Engine.buildDictionary(from: directory, to: dictionary)
    let engine = try Engine(dictionary: dictionary, userDictionary: nil)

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
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try """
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
    """.write(to: directory.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: directory.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    let dictionary = directory.appending(path: "dictionary.bin")
    try Engine.buildDictionary(from: directory, to: dictionary)
    let engine = try Engine(dictionary: dictionary, userDictionary: nil)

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
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try """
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
    """.write(to: directory.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: directory.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    let dictionary = directory.appending(path: "dictionary.bin")
    try Engine.buildDictionary(from: directory, to: dictionary)
    let engine = try Engine(dictionary: dictionary, userDictionary: nil)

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
