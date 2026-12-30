import Foundation
import Testing
import TirCore

@Test func doubledNBeforeGlideInPreedit() {
    let engine = Engine()
    var composition = Composition(engine: engine)
    for key in "kinny" { _ = composition.handle(.text(String(key))) }
    #expect(composition.marked == "きんy")
    _ = composition.handle(.text("u"))
    #expect(composition.marked == "きんゆ")
    _ = composition.handle(.text("u"))
    #expect(composition.marked == "きんゆう")
    #expect(composition.handle(.enter) == "きんゆう")

    for (key, expected) in [(Key.function(6), "きんゆう"), (.function(7), "キンユウ"),
                            (.function(8), "ｷﾝﾕｳ"), (.space, "金融")] {
        for character in "kinnyuu" { _ = composition.handle(.text(String(character))) }
        _ = composition.handle(key)
        #expect(composition.handle(.enter) == expected)
    }

    for (keys, text) in [
        ("unnyou", "うんよう"), ("shinnya", "しんや"), ("sennyou", "せんよう"),
        ("kinnyuwo", "きんゆを"), ("kinnyounoyoru", "きんようのよる"),
        ("kinnyuukikan", "きんゆうきかん"), ("kinnyuuha", "きんゆうは"),
        ("nihonnokinnyuu", "にほんのきんゆう"), ("kin'yuu", "きんゆう"),
        ("kin'nyuu", "きんにゅう"), ("kinyuu", "きにゅう"),
        ("shinnyuu", "しんにゅう"), ("shinnyuushain", "しんにゅうしゃいん"),
        ("shinnyou", "しんにょう"), ("konnyaku", "こんにゃく"),
        ("konnichiha", "こんにちは"), ("nnya", "んや"), ("nnyu", "んゆ"), ("nnyo", "んよ"),
        ("honnya", "ほんや"), ("bunnya", "ぶんや"), ("kinnyoubi", "きんようび"),
    ] {
        #expect(engine.reading(keys) == text, Comment(rawValue: keys))
    }
    #expect(engine.candidates("kinyuu").first?.text == "記入")
    for key in "kinnyu" { _ = composition.handle(.text(String(key))) }
    _ = composition.handle(.space)
    #expect(composition.handle(.enter) == "禁輸")
}

@Test func nasalGlideAlternatives() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    let words = [
        "こんや\t0\t0\t100\t今夜", "ほんや\t0\t0\t100\t本屋",
        "きんようび\t0\t0\t100\t金曜日", "ぶんや\t0\t0\t100\t分野",
        "こんにゃく\t0\t0\t100\tこんにゃく", "にゃんこ\t0\t0\t100\tにゃんこ",
        "しんにょう\t0\t0\t2548\tしんにょう", "しんよう\t0\t0\t0\t信用", "こんやく\t0\t0\t0\t婚約",
        "きにゅう\t0\t0\t100\t記入", "きんゆう\t0\t0\t0\t金融", "きんゆうきかん\t0\t0\t100\t金融機関", "は\t0\t0\t100\tは",
        "きん\t0\t0\t100\t金", "にゅうがく\t0\t0\t300\t入学", "がく\t0\t0\t200\t学",
        "にゅうし\t0\t0\t200\t入試",
        "ひょうじゅんにゅうりょく\t0\t0\t100\t標準入力",
        "にほん\t0\t0\t100\t日本", "にゅうこく\t0\t0\t100\t入国",
        "きんにゅうじがわ\t0\t0\t100\t金熊寺川",
        "さむく\t0\t0\t100\t寒く", "なる\t0\t0\t100\tなる", "らしい\t0\t0\t100\tらしい",
        "ごかく\t0\t0\t100\t互角", "かく\t0\t0\t100\t核",
        "ごかくにん\t0\t0\t100\tご確認", "よろしく\t0\t0\t100\tよろしく",
        "よろしくおねがいします\t0\t0\t100\tよろしくおねがいします",
        "おねがいします\t0\t0\t100\tお願いします", "きのう\t0\t0\t100\t機能", "おう\t0\t0\t100\t王",
        "ごへんしん\t0\t0\t100\tご返信", "ありがとうございます\t0\t0\t100\tありがとうございます",
        "かくにん\t0\t0\t100\t確認", "へんしん\t0\t0\t100\t返信", "ありがとう\t0\t0\t100\tありがとう",
        "くも\t0\t0\t100\t雲", "くもん\t0\t0\t100\t公文", "の\t0\t0\t100\tの", "おす\t0\t0\t100\t押す",
        "おしね\t0\t0\t100\t晩稲",
        "ご\t0\t0\t100\tご", "かくに\t0\t0\t400\t角煮", "へんし\t0\t0\t400\t変死",
        "しえん\t0\t0\t100\t支援", "しえな\t0\t0\t500\tシエナ",
        "れんあい\t0\t0\t3730\t恋愛", "うんえい\t0\t0\t3300\t運営",
        "きんうん\t0\t0\t5087\t金運", "しんおん\t0\t0\t6249\t心音",
        "たんに\t0\t0\t2786\t単に", "たんい\t0\t0\t3985\t単位",
        "げんにん\t0\t0\t6668\t現任", "げんいん\t0\t0\t3390\t原因", "しゃ\t0\t0\t348\t者",
        "げんいんしゃ\t0\t0\t5500\t原因者", "けんしゅう\t0\t0\t100\t研修", "こうしゅう\t0\t0\t300\t講習",
        "しゃだん\t0\t0\t300\t遮断",
        "かい\t0\t0\t500\t会", "かいめい\t0\t0\t300\t解明",
        "ぶん\t0\t0\t500\t分", "ぶんせき\t0\t0\t300\t分析",
        "けん\t0\t0\t500\t件", "けんしょう\t0\t0\t300\t検証",
        "ため\t0\t0\t100\tため", "に\t0\t0\t100\tに",
        "から\t0\t0\t100\tから", "ひきつぐ\t0\t0\t100\t引き継ぐ",
    ]
    try words.joined(separator: "\n").write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)

    for (keys, text) in [
        ("konnyahasamukunarurashii", "今夜は寒くなるらしい"), ("konya", "今夜"), ("kon'ya", "今夜"),
        ("honya", "本屋"), ("honnya", "本屋"), ("kinyoubi", "金曜日"), ("kinnyoubi", "金曜日"),
        ("bunya", "分野"), ("bunnya", "分野"), ("konnyaku", "こんにゃく"),
        ("nyanko", "にゃんこ"), ("shinnyou", "しんにょう"), ("kinyuu", "記入"), ("kinnyuu", "金融"),
        ("hyoujunnyuuryoku", "標準入力"), ("nihonnyuukoku", "日本入国"),
        ("kinnyuugaku", "金融学"), ("kinnyuukikan", "金融機関"), ("kinnyuujigawa", "金熊寺川"),
        ("gokakuninonegaishimasu", "ご確認お願いします"), ("gohenshinonegaishimasu", "ご返信お願いします"),
        ("shienarigatou", "支援ありがとう"),
        ("rennai", "恋愛"), ("unnei", "運営"), ("kinnun", "金運"), ("shinnon", "心音"),
        ("gennin", "原因"), ("gen'nin", "現任"), ("genninsha", "現任者"), ("genninshano", "現任者の"),
        ("genninshakenshuu", "現任者研修"), ("genninshakarahikitsugu", "現任者から引き継ぐ"),
        ("genninkenshuu", "現任研修"), ("genninkoushuu", "現任講習"),
    ] {
        let candidates = engine.candidates(keys)
        #expect(candidates.first?.text == text, Comment(rawValue: keys))
        #expect(engine.candidates(keys, limit: 1) == Array(candidates.prefix(1)))
        #expect(candidates.allSatisfy { $0.segments.map(\.raw).joined() == keys })
    }
    #expect(engine.candidates("kinyuu").contains { $0.text == "金融" })
    #expect(engine.reading("rennai") == "れんない")
    #expect(engine.candidates("tanni", limit: 2).map(\.text) == ["単に", "単位"])
    #expect(engine.candidates("tan'i").first?.text == "単位")
    #expect(!engine.candidates("tan'ni").contains { $0.text == "単位" })
    #expect(!engine.candidates("tani").contains { $0.text == "単位" })
    #expect(engine.lattice("gennin", context: "事故の")[0].count { $0.text == "原因" } == 1)
    #expect(engine.candidates("shinnyou", limit: 2).map(\.text) == ["しんにょう", "信用"])
    #expect(engine.reading("kinnyuukikan") == "きんゆうきかん")
    #expect(engine.reading("kinnyuugaku") == "きんゆうがく")
    #expect(engine.reading("kinnyuushisutemu") == "きんゆうしすてむ")
    #expect(engine.reading("nihonnyuukoku") == "にほんにゅうこく")
    #expect(engine.reading("hyoujunnyuuryoku") == "ひょうじゅんにゅうりょく")
    #expect(engine.reading("kinnyuujigawani") == "きんにゅうじがわに")

    for (keys, context, expected) in [
        ("genninkaimei", "", "原因解明"), ("genninbunseki", "", "原因分析"),
        ("genninkenshou", "", "原因検証"), ("genninkaimeinotameni", "事故の", "原因解明のために"),
        ("genninkenshuu", "", "現任研修"), ("genninshadan", "", "原因遮断"),
    ] {
        let label = Comment(rawValue: keys)
        #expect(engine.candidates(keys, context: context, limit: 1).first?.text == expected, label)
        for live in [false, true] {
            for idle in [false, true] {
                var composition = Composition(engine: engine, live: live)
                composition.context = context
                for key in keys {
                    #expect(composition.handle(.text(String(key))) == "", label)
                    if idle {
                        let candidates = engine.candidates(composition.raw, context: context, limit: Composition.searchLimit)
                        composition.offer(candidates, generation: composition.generation)
                    }
                }
                if live { #expect(composition.marked == expected, label) }
                #expect(composition.handle(.space) == "", label)
                #expect(composition.handle(.enter) == expected, label)
            }
        }
    }
    #expect(engine.candidates("gen'ninkaimei").first?.text == "現任解明")

    let greeting = engine.candidates("yoroshikuonegaishimasu").map(\.text)
    #expect(greeting.first == "よろしくお願いします")
    #expect(greeting.contains("よろしくおねがいします"))
    var composition = Composition(engine: engine)
    for (segments, words, kana) in [
        (["gokakunin", "yoroshiku", "onegaishimasu"], ["ご確認", "よろしく", "お願いします"], "ごかくににょろしくおねがいします"),
        (["gohenshin", "arigatougozaimasu"], ["ご返信", "ありがとうございます"], "ごへんしなりがとうございます"),
        (["kakunin", "yoroshiku"], ["確認", "よろしく"], "かくににょろしく"),
        (["henshin", "arigatou"], ["返信", "ありがとう"], "へんしなりがとう"),
    ] {
        let keys = segments.joined()
        let candidate = engine.candidates(keys).first { $0.text == words.joined() }
        #expect(candidate?.segments.map(\.text) == words, Comment(rawValue: keys))
        #expect(candidate?.segments.map(\.raw) == segments)
        var live = Composition(engine: engine, live: true)
        for key in keys { #expect(live.handle(.text(String(key))) == "") }
        #expect(live.marked == words.joined(), Comment(rawValue: keys))
        #expect(live.handle(.space) == "")
        #expect(live.handle(.enter) == words.joined(), Comment(rawValue: keys))

        composition.restore(keys)
        _ = composition.handle(.function(6))
        #expect(composition.handle(.enter) == kana)
    }
    var uppercase = Composition(engine: engine, live: true)
    for key in "KAKUNINYOROSHIKU" { #expect(uppercase.handle(.text(String(key))) == "") }
    #expect(uppercase.marked == "確認よろしく")

    var offered = Composition(engine: engine, live: true)
    #expect(offered.handle(.text("kakuninyoroshi")) == "")
    let offeredSegments = [Segment(raw: "kaku", text: "各"), Segment(raw: "ninyoro", text: "ニョロ"),
                           Segment(raw: "shi", text: "市")]
    offered.offer([Candidate(segments: offeredSegments, cost: 0)], generation: offered.generation)
    #expect(offered.marked == "各ニョロ市")
    for key in "ku" { #expect(offered.handle(.text(String(key))) == "") }
    #expect(offered.marked.hasPrefix("各"))

    #expect(engine.candidates("kinou").first?.text == "機能")
    for keys in ["kumonos", "kumonosh", "kumonosu", "kumonosuga", "kumonoshine"] {
        #expect(!engine.lattice(keys)[0].contains { $0.text == "公文" }, Comment(rawValue: keys))
    }
    for key in "kumonos" { _ = composition.handle(.text(String(key))) }
    #expect(composition.marked == "くものs")

    let raw = "konnyahasamukunarurashii"
    #expect(engine.candidates(raw).first?.segments.first?.raw == "konnya")
    #expect(engine.lattice(raw)[0].contains { $0.text == raw })
    #expect(engine.reading(raw) == "こんにゃはさむくなるらしい")
    composition.restore(raw)
    _ = composition.handle(.function(6))
    #expect(composition.handle(.enter) == "こんにゃはさむくなるらしい")

    let user = root.appending(path: "user.tsv")
    try "こんにゃ\t今ニャ\nきんゆう\t金融テスト\nkinnyuu\tローマ字登録\n".write(
        to: user, atomically: true, encoding: .utf8)
    let customized = try Engine(dictionary: file, userDictionary: user)
    #expect(customized.candidates("konnya").first?.text == "今ニャ")
    #expect(!customized.lattice("konnya")[0].contains { $0.text == "今夜" })
    #expect(customized.candidates("kinnyuu", limit: 2).map(\.text).sorted() == ["ローマ字登録", "金融テスト"])

    try """
    きんにゅう\t金入
    にほんにゅうこく\t入国テスト
    ごへんしなりがとうございます\t返信テスト
    たんい\t計測単位
    れんない\t連内
    れんあい\t恋愛相談
    unnei\t運営テスト
    うんえい\t運営登録
    """.write(to: user, atomically: true, encoding: .utf8)
    let literal = try Engine(dictionary: file, userDictionary: user)
    #expect(literal.candidates("nihonnyuukoku").first?.text == "入国テスト")
    #expect(literal.reading("kinnyuu") == "きんにゅう")
    #expect(literal.candidates("kinnyuu").first?.text == "金入")
    #expect(literal.candidates("gohenshinarigatougozaimasu").first?.text == "返信テスト")
    #expect(literal.candidates("tanni").first?.text == "単に")
    #expect(literal.candidates("tanni").contains { $0.text == "計測単位" })
    #expect(literal.candidates("tan'i").first?.text == "計測単位")
    #expect(literal.candidates("rennai").first?.text == "連内")
    #expect(literal.candidates("rennai").contains { $0.text == "恋愛相談" })
    #expect(literal.candidates("unnei").first?.text == "運営テスト")
    #expect(literal.candidates("unnei").contains { $0.text == "運営登録" })
    let userOnly = try Engine(dictionary: nil, userDictionary: user)
    #expect(userOnly.candidates("tanni").contains { $0.text == "計測単位" })

    try "re\t返信\nうん\t雲\nげん\t源\n".write(to: user, atomically: true, encoding: .utf8)
    let prefixes = try Engine(dictionary: file, userDictionary: user)
    for (keys, text) in [("rennai", "恋愛"), ("unnei", "運営"), ("gennin", "原因")] {
        for live in [false, true] {
            var session = Composition(engine: prefixes, live: live)
            for key in keys { _ = session.handle(.text(String(key))) }
            _ = session.handle(.space)
            #expect(session.choices.contains(text), Comment(rawValue: keys))
        }
    }

    try "re\tれ\nna\tに\na\tあ\ni\tい\n".write(
        to: root.appending(path: "romanji-hiragana.tsv"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let remapped = try Engine(dictionary: file, userDictionary: nil)
    #expect(remapped.reading("rennai") == "れんにい")
    #expect(!remapped.candidates("rennai").contains { $0.text == "恋愛" })
}
