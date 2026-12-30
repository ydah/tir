import Foundation
import Testing
import TirCore

@Test func conversionContinuesACompoundAfterItsFirstHalfWasCommitted() throws {
    let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    try """
    きかん	0	0	600	期間
    きかん	1	1	100	機関
    こうつう	0	0	2000	交通
    でんし	0	0	2000	電子
    かんこう	0	0	2000	観光
    こくさい	0	0	2000	国際
    しんせい	0	0	1200	申請
    こうつうきかん	0	0	900	交通機関
    しんせいきかん	1	1	400	申請機関
    かんりきかん	0	0	100	管理機関
    きょうと	0	0	2000	京都
    きょうときかん	0	0	900	京\u{FA26}機関
    しけん	0	0	2000	試験
    しけんきかん	0	0	900	試験機関
    試験きかん	0	0	100	試験期間
    けんきゅう	0	0	2000	研究
    けんきゅうきかん	0	0	900	研究機関
    ほうそう	0	0	2000	放送
    ほうそうきかん	0	0	-2147483648	放送機関
    こうつうきかん	0	0	950	交通機関
    こうつうきかん	0	0	950	公通期間
    でんしきかん	0	0	900	電子機器
    かんこうきげん	0	0	900	観光機関
    かんこうきかん	0	0	900	観光\u{FE00}機関
    こくさいきかん	0	0	900	国際機関
    こくさいきかん	0	0	900	国際期間
    きかんし	0	0	500	機関誌
    し	0	0	300	師
    を	0	0	300	を
    だ	0	0	300	だ
    だった	0	0	300	だった
    だったので	0	0	300	だったので
    だったら	0	0	300	だったら
    だろ	0	0	300	だろ
    だろう	0	0	300	だろう
    だけ	0	0	300	だけ
    だけど	0	0	300	だけど
    なら	0	0	300	なら
    ならば	0	0	300	ならば
    から	0	0	300	から
    まで	0	0	300	まで
    だい	0	0	300	台
    からだ	0	0	300	体
    ならう	0	0	300	習う
    """.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "3\n0\n400\n-900\n400\n0\n0\n-900\n0\n0\n".write(to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)
    let plain = engine.candidates("kikan")
    #expect(plain.first?.text == "期間")
    #expect(engine.candidates("交通きかん").first?.text == "交通機関")
    #expect(engine.candidates("試験きかん").first?.text == "試験期間")
    #expect(engine.candidates("研究kikanshi").first?.text == "研究機関師")
    for previous in ["通", "交通\n", "交\n通", "交通の", "電子", "観光", "国際", "道路", "申請",
                     "管理", "放送", "京\u{FA26}", "交\u{FE00}通", "交通\u{FE00}", "\u{0600}交通"] {
        #expect(engine.candidates("kikan", context: previous) == plain)
    }
    for input in ["kikanshi", "きかんだい", "きかんからだ", "きかんならう", "きかんかんり", "git", "12+3"] {
        #expect(engine.candidates(input, context: "交通") == engine.candidates(input))
    }
    for (input, expected) in [
        ("kikan", "機関"), ("キカン", "機関"), ("きかんを", "機関を"), ("kikanda", "機関だ"),
        ("kikandatta", "機関だった"), ("きかんだったので", "機関だったので"), ("kikandattara", "機関だったら"),
        ("kikandaro", "機関だろ"), ("kikandarou", "機関だろう"), ("kikandake", "機関だけ"),
        ("kikandakedo", "機関だけど"), ("きかんなら", "機関なら"),
        ("kikannaraba", "機関ならば"), ("きかんから", "機関から"), ("kikanmade", "機関まで"),
    ] {
        let choices = engine.candidates(input, context: "公共交通")
        #expect(choices.first?.text == expected)
        #expect(choices.allSatisfy { $0.segments.map(\.raw).joined() == input })
        #expect(choices.map(\.cost) == choices.map(\.cost).sorted())
        #expect(engine.candidates(input, context: "公共交通", limit: 1) == Array(choices.prefix(1)))
        for eager in [false, true] {
            var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: eager)
            session.context = "交通"
            for key in input { session.handle(.text(String(key))) }
            #expect(session.marked == expected)
            #expect(session.candidates == choices)
            #expect(session.handle(.enter) == expected)
        }
    }
    #expect(engine.candidates("kikandatta.", context: "交通").first?.text == "機関だった。")
    #expect(engine.candidates("kikankarada.", context: "交通") == engine.candidates("kikankarada."))
    #expect(engine.candidates("kikandatta", context: "国際") == engine.candidates("kikandatta"))
    var session = Composition(engine: engine, live: true)
    session.context = "交通"
    session.handle(.text("kikan"))
    session.handle(.text("w"))
    #expect(session.marked == "機関w")
    session.context = "道路"
    session.handle(.text("o"))
    #expect(session.marked == "期間を")

    var learned = Composition(engine: engine, live: true)
    learned.context = "交通"
    learned.preferences = ["kikan": ["期間": 800]]
    learned.handle(.text("kikan"))
    #expect(learned.marked == "期間")
    learned.handle(.text("datta"))
    #expect(learned.marked == "期間だった")

    let user = root.appending(path: "user.tsv")
    try "交通きかん\t通学\n研究きかん\t研究科".write(to: user, atomically: true, encoding: .utf8)
    let mixed = try Engine(dictionary: file, userDictionary: user)
    #expect(mixed.candidates("交通きかん").first?.text == "通学")
    #expect(mixed.candidates("研究きかん").first?.text == "研究科")
    try "交通\t乗車".write(to: user, atomically: true, encoding: .utf8)
    let prefix = try Engine(dictionary: file, userDictionary: user)
    #expect(prefix.candidates("交通きかん").first?.text == "乗車期間")
    for (entry, inputs) in [
        ("きかん\t帰還", ["kikanwo", "kikandatta"]), ("kikan\t帰還", ["kikanwo", "kikandatta"]),
        ("きかんを\t独自語", ["kikanwo"]), ("きかんだった\t独自語", ["kikandatta"]),
    ] {
        try entry.write(to: user, atomically: true, encoding: .utf8)
        let customized = try Engine(dictionary: file, userDictionary: user)
        for input in inputs {
            #expect(customized.candidates(input, context: "交通") == customized.candidates(input))
        }
        if entry.hasSuffix("帰還") { #expect(customized.candidates("交通kikan").first?.text == "交通帰還") }
    }
    for (entry, suffixes) in [
        ("きかんし\t広報誌", [("きかんし", "を"), ("kikanshi", "wo")]),
        ("きかん\t帰還\nきかんし\t広報誌", [("きかんし", "を"), ("kikanshi", "wo")]),
        ("kikan\t帰還\nkikanshi\t広報誌", [("kikanshi", "wo")]),
    ] {
        try entry.write(to: user, atomically: true, encoding: .utf8)
        let customized = try Engine(dictionary: file, userDictionary: user)
        for (suffix, particle) in suffixes {
            for (input, expected) in [("研究" + suffix, "研究広報誌"), ("研究" + suffix + particle, "研究広報誌を")] {
                #expect(customized.candidates(input).first?.text == expected)
                for eager in [false, true] {
                    var session = Composition(engine: customized, live: true, autoCommit: true, eagerPreviewCandidates: eager)
                    for key in input { session.handle(.text(String(key))) }
                    #expect(session.marked == expected)
                    session.handle(.space)
                    #expect(session.choices.first == expected)
                }
            }
        }
    }
}

@Test func compoundContinuationSurvivesPastCopulaConnectionCosts() throws {
    let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    try """
    きかん	0	0	600	期間
    きかん	1	1	100	機関
    こうつう	0	0	2000	交通
    こうつうきかん	0	0	900	交通機関
    だっ	2	2	150	だっ
    た	0	0	150	た
    か	0	0	150	か
    かな	0	0	150	かな
    かも	0	0	150	かも
    から	0	0	150	から
    の	0	0	150	の
    のに	0	0	150	のに
    のでしょう	0	0	150	のでしょう
    """.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "3\n0\n400\n0\n400\n0\n1100\n0\n0\n0\n"
        .write(to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)
    for (input, suffix) in [
        ("kikandatta", "だった"), ("きかんだった", "だった"),
        ("kikandattaka", "だったか"), ("きかんだったかな", "だったかな"),
        ("kikandattakamo", "だったかも"), ("kikandattakara", "だったから"),
        ("kikandattano", "だったの"), ("きかんだったのに", "だったのに"),
        ("kikandattanodeshou", "だったのでしょう"),
    ] {
        let expected = "機関" + suffix
        #expect(engine.candidates(input).first?.text == "期間" + suffix)
        let choices = engine.candidates(input, context: "交通")
        #expect(choices.first?.text == expected)
        #expect(engine.candidates(input, context: "交通", limit: 1) == Array(choices.prefix(1)))
        var manual = Composition(engine: engine)
        manual.context = "交通"
        manual.handle(.text(input))
        manual.handle(.space)
        #expect(manual.choices.first == expected)
        #expect(manual.handle(.enter) == expected)

        for eager in [false, true] {
            var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: eager)
            session.context = "交通"
            for key in input { session.handle(.text(String(key))) }
            #expect(session.marked == expected)
            #expect(session.candidates.first?.text == expected)
            if suffix == "だった" { #expect(session.candidates == choices) }
            var menu = session
            menu.handle(.space)
            #expect(menu.choices.first == expected)
            #expect(menu.handle(.enter) == expected)
            #expect(session.handle(.enter) == expected)
        }
    }
    for input in ["kikandattanso", "kikandattai"] {
        #expect(engine.candidates(input, context: "交通") == engine.candidates(input))
    }
}

@Test func conversionUsesWholeTopicsFromThePreviousSentence() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    try """
    かてい	0	0	300	仮定
    かてい	0	0	500	家庭
    こうてい	0	0	300	工程
    こうてい	0	0	500	校庭
    きかん	0	0	300	期間
    きかん	0	0	500	機関
    なお	0	0	800	なお
    """.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)

    let context = "新しい家庭が隣へ越してきた。"
    let plain = engine.candidates("katei")
    let topical = engine.candidates("katei", context: context)
    #expect(plain.first?.text == "仮定")
    #expect(topical.first?.text == "家庭")
    #expect(topical.first?.segments.map(\.raw).joined() == "katei")
    #expect(topical.map(\.cost) == topical.map(\.cost).sorted())
    #expect(engine.candidates("katei", context: context, limit: 1) == Array(topical.prefix(1)))
    let prefix = String(repeating: "x", count: 61)
    var session = Composition(engine: engine, live: true)
    session.context = context
    session.handle(.text(prefix + "kate"))
    let parts = [Segment(raw: prefix, text: "安定"), Segment(raw: "ka", text: "科"), Segment(raw: "te", text: "手")]
    session.offer([Candidate(segments: parts, cost: 0)], generation: session.generation)
    #expect(session.handle(.text("i")) == "安定")
    session.context = "安定"
    #expect(session.candidates == topical)
    #expect(session.marked == "家庭")
    for key in [Key.space, .up, .down] {
        var selection = session
        #expect(selection.handle(key) == "")
        #expect(selection.candidates == topical)
        #expect(selection.handle(.enter) == "家庭")
        #expect(selection.candidates.isEmpty)
    }
    #expect(engine.candidates("こうてい", context: "校庭を走る生徒が増えた。そこで、").first?.text == "校庭")
    for (keys, previous, expected) in [
        ("katei", context + "明日の朝に訪ねる予定の", "家庭"),
        ("koutei", "校庭を走る生徒が増えた。中でも気になったのは、あの", "校庭"),
        ("kikan", "周辺には複数の医療機関がある。このうち二つの", "機関"),
        ("kikan", "周辺には複数の医療機関がある。それらのうち一部の", "機関"),
    ] {
        let choices = engine.candidates(keys, context: previous)
        #expect(choices.first?.text == expected)
        #expect(choices.first?.segments.map(\.raw).joined() == keys)
        #expect(engine.candidates(keys, context: previous, limit: 1) == Array(choices.prefix(1)))
    }
    for previous in ["周辺には医療機関がある。近くの", "周辺には医療機関がある。そのうち訪ねる別の"] {
        #expect(engine.candidates("kikan", context: previous) == engine.candidates("kikan"))
    }

    let clipped = "𠮷家庭" + String(repeating: "あ", count: 45) + "。"
    let splitSurrogate = "𠮷家庭" + String(repeating: "あ", count: 44) + "。"
    let splitVariant = "吉\u{FE00}家庭" + String(repeating: "あ", count: 44) + "。"
    for unrelated in [
        "家庭では", "雨が降った。家庭では", "校庭が見えた。", "大家庭が引っ越した。",
        "大家庭が三つ並んでいる。このうち一つの",
        context + "雨が降った。", context + "その日の午後になって", context + "\n",
        context + String(repeating: "あ", count: 16) + "の",
        clipped, String(decoding: clipped.utf16.suffix(48), as: UTF16.self),
        String(decoding: splitSurrogate.utf16.suffix(48), as: UTF16.self),
        String(decoding: splitVariant.utf16.suffix(48), as: UTF16.self),
    ] {
        #expect(engine.candidates("katei", context: unrelated) == plain)
    }
    #expect(engine.candidates("なおかてい", context: context) == engine.candidates("なおかてい"))

    let user = root.appending(path: "user.tsv")
    for (keys, previous, entry, text) in [
        ("katei", context, "かてい\t過程", "過程"),
        ("kateinao", "家庭。", "かていなお\t独自語", "独自語"),
        ("koutei", "校庭を走る生徒が増えた。", "koutei\t肯定", "肯定"),
        ("kateinao", "家庭。", "kateinao\t独自語", "独自語"),
    ] {
        try entry.write(to: user, atomically: true, encoding: .utf8)
        let customized = try Engine(dictionary: file, userDictionary: user)
        let choices = customized.candidates(keys, context: previous)
        #expect(choices.first?.text == text)
        #expect(choices == customized.candidates(keys))
    }
}

@Test func sentenceInitialKinouUsesPastNarrativeCues() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    try """
    きのう	0	0	500	機能
    きのう	0	0	1300	昨日
    は	0	0	500	は
    ともだち	0	0	500	友達
    と	0	0	500	と
    あそんだ	0	0	500	遊んだ
    ほん	0	0	500	本
    を	0	0	500	を
    よんだ	0	0	500	読んだ
    こうえん	0	0	500	公園
    に	0	0	500	に
    いった	0	0	500	行った
    いきました	0	0	500	行きました
    へんこう	0	0	500	変更
    たいおうした	0	0	500	対応した
    やすみ	0	0	500	休み
    あめ	0	0	500	雨
    きょう	0	0	500	今日
    つかう	0	0	500	使う
    もうしこみ	0	0	500	申し込み
    だった	0	0	500	だった
    でした	0	0	500	でした
    べんり	0	0	500	便利
    です	0	0	500	です
    つかえ	0	0	500	使え
    なかった	0	0	500	なかった
    """.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)

    for (input, expected) in [
        ("kinouhayasumideshita", "昨日は休みでした"),
        ("きのうはやすみでした", "昨日は休みでした"),
        ("kinouhayasumidatta", "昨日は休みだった"),
        ("kinouhayasumidatta.kyouhatsukau.", "昨日は休みだった。今日は使う。"),
        ("きのうはあめでした", "昨日は雨でした"),
        ("kinouhatomodachitoasonda", "昨日は友達と遊んだ"),
        ("kinouhahonwoyonda", "昨日は本を読んだ"),
        ("kinouhakouenniitta", "昨日は公園に行った"),
        ("kinouhakouenniikimashita", "昨日は公園に行きました"),
        ("kinouhahenkounitaioushita", "機能は変更に対応した"),
        ("kinou", "機能"),
        ("kinouhabenridesu", "機能は便利です"),
        ("kinouhabenrideshita", "機能は便利でした"),
        ("kinouhabenridatta", "機能は便利だった"),
        ("きのうはもうしこみでした", "機能は申し込みでした"),
        ("kinouhatsukaenakatta", "機能は使えなかった"),
    ] {
        let candidates = engine.candidates(input)
        #expect(candidates.first?.text == expected)
        #expect(candidates.first?.segments.map(\.raw).joined() == input)
        for eager in [false, true] {
            var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: eager)
            for key in input { session.handle(.text(String(key))) }
            #expect(session.marked == expected)
            #expect(session.handle(.enter) == expected)
        }
    }
    let input = "kinouhayasumideshita"
    let technicalContext = "新しい機能を追加しました。"
    #expect(engine.candidates(input, context: technicalContext).first?.text == "機能は休みでした")
    let user = root.appending(path: "user.tsv")
    try "きのう\t紀能\n".write(to: user, atomically: true, encoding: .utf8)
    let customized = try Engine(dictionary: file, userDictionary: user)
    #expect(customized.candidates(input).first?.text == "紀能は休みでした")
    for (engine, context, preferences, expected) in [
        (engine, technicalContext, [:], "機能は休みでした"),
        (engine, "", ["kinou": ["機能": 800]], "機能は休みでした"),
        (customized, "", [:], "紀能は休みでした"),
    ] {
        var session = Composition(engine: engine, live: true)
        session.context = context
        session.preferences = preferences
        for key in input { session.handle(.text(String(key))) }
        #expect(session.handle(.enter) == expected)
    }
}

@Test func localWordChoiceRespectsParticlesSpellingAndUserEntries() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    try """
    きじ	0	0	300	記事
    きゃく	0	0	300	客
    を	0	0	300	を
    のせる	0	0	300	乗せる
    のせる	0	0	445	載せる
    おんど	0	0	300	温度
    はかっ	0	0	300	図っ
    はかっ	0	0	500	測っ
    た	0	0	300	た
    あめ	0	0	300	雨
    が	0	0	300	が
    ふる	0	0	300	フル
    ふる	0	0	1095	降る
    こうしゃ	0	0	300	後者
    こうしゃ	0	0	500	降車
    じこ	0	0	300	事故
    の	0	0	300	の
    げんいん	0	0	500	原因
    げんにん	0	0	1500	現任
    しゃ	0	0	300	者
    """.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)

    for (input, expected) in [
        ("kijiwonoseru", "記事を載せる"),
        ("きじをのせる。きゃくをのせる", "記事を載せる。客を乗せる"),
        ("おんどをはかった", "温度を測った"),
        ("amegafuru", "雨が降る"),
        ("amewofuru", "雨をフル"),
        ("amegakousha", "雨が後者"),
        ("jikonogennin", "事故の原因"),
        ("jikonogennin?", "事故の原因?"),
        ("jikonogennin！", "事故の原因！"),
        ("jikonogen'in", "事故の原因"),
        ("jikonogen'nin", "事故の現任"),
        ("jikonogen'nin?", "事故の現任?"),
        ("じこのげんにん", "事故の現任"),
        ("jikonogenninsha", "事故の現任者"),
        ("jikonogenninsha!", "事故の現任者!"),
        ("gennin", "現任"),
        ("gennin!", "現任!"),
    ] {
        let choices = engine.candidates(input)
        #expect(choices.first?.text == expected)
        #expect(choices.first?.segments.map(\.raw).joined() == input)
        #expect(engine.candidates(input, limit: 1) == Array(choices.prefix(1)))
    }
    #expect(engine.reading("jikonogennin") == "じこのげんにん")
    #expect(engine.candidates("jikonogennin").contains { $0.text == "事故の現任" })
    for (input, context, expected) in [
        ("gennin", "車が起こした事故の", "原因"),
        ("gennin!", "車が起こした事故の", "原因!"),
        ("gennin？", "事故の", "原因？"),
        ("gennin", "事故で", "現任"),
        ("gennin", "無事故の", "現任"),
        ("gennin", "事故の\n", "現任"),
        ("gen'nin", "事故の", "現任"),
        ("gen'nin!", "事故の", "現任!"),
        ("げんにん", "事故の", "現任"),
        ("genninsha", "事故の", "現任者"),
    ] {
        let choices = engine.candidates(input, context: context)
        #expect(choices.first?.text == expected)
        #expect(choices.allSatisfy { $0.segments.map(\.raw).joined() == input })
        #expect(engine.candidates(input, context: context, limit: 1) == Array(choices.prefix(1)))
    }

    let user = root.appending(path: "user.tsv")
    try "のせる\t乗せる\nげんにん\t厳任\n".write(to: user, atomically: true, encoding: .utf8)
    let customized = try Engine(dictionary: file, userDictionary: user)
    #expect(customized.candidates("kijiwonoseru").first?.text == "記事を乗せる")
    #expect(customized.candidates("jikonogennin").first?.text == "事故の厳任")
    #expect(customized.candidates("gennin", context: "事故の").first?.text == "厳任")
    #expect(customized.candidates("gennin?", context: "事故の").first?.text == "厳任?")

    try "じこ\t自己\n".write(to: user, atomically: true, encoding: .utf8)
    let customNoun = try Engine(dictionary: file, userDictionary: user)
    #expect(customNoun.candidates("jikonogennin").first?.text == "自己の現任")
}

@Test func programmingLanguageNounsRespectSpellingAndWordBoundaries() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    try """
    の	0	0	500	の
    を	0	0	500	を
    な	0	0	500	な
    きのう	0	0	500	機能
    かく	0	0	500	書く
    こうど	0	0	500	高度
    こーど	0	0	800	コード
    かた	0	0	500	方
    かた	0	0	2800	型
    かたち	0	0	500	形
    かたがき	0	0	500	肩書き
    """.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)

    for (input, expected) in [
        ("rubynokoudo", "Rubyのコード"),
        ("rubynokoudo!", "Rubyのコード!"),
        ("JavaScriptnokoudowokaku", "JavaScriptのコードを書く"),
        ("pythonnokoudo", "Pythonのコード"),
        ("swiftnokata", "Swiftの型"),
        ("swiftnokata?", "Swiftの型?"),
        ("swiftnokata？", "Swiftの型？"),
        ("rubynokoudonakinou", "Rubyの高度な機能"),
        ("swiftnokatachi", "Swiftの形"),
        ("swiftnokatachi!", "Swiftの形!"),
        ("swiftnokatagaki", "Swiftの肩書き"),
        ("rubyのこうど", "Rubyの高度"),
        ("swiftのかた", "Swiftの方"),
        ("gitnokoudo", "gitの高度"),
        ("koudo", "高度"),
        ("koudo!", "高度!"),
        ("kata", "方"),
        ("kata?", "方?"),
        ("swift_nokata", "swift_nokata"),
    ] {
        let choices = engine.candidates(input)
        #expect(choices.first?.text == expected)
        #expect(choices.first?.segments.map(\.raw).joined() == input)
        #expect(engine.candidates(input, limit: 1) == Array(choices.prefix(1)))
    }
    #expect(engine.reading("koudo") == "こうど")
    #expect(engine.lattice("rubynokoudo")[0].contains { $0.text == "rubynokoudo" })

    let user = root.appending(path: "user.tsv")
    try "かた\t肩\nこうど\t硬度\n".write(to: user, atomically: true, encoding: .utf8)
    let customized = try Engine(dictionary: file, userDictionary: user)
    #expect(customized.candidates("swiftnokata").first?.text == "Swiftの肩")
    #expect(customized.candidates("swiftnokata?").first?.text == "Swiftの肩?")
    #expect(customized.candidates("rubynokoudo").first?.text == "Rubyの硬度")
}

@Test func contextualHomophonesRespectTheNeighborAndUserDictionary() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    try """
    しかい	0	0	300	視界
    しかい	0	0	800	司会
    ぎんこう	0	0	500	銀行
    を	0	0	100	を
    に	0	0	100	に
    つとめる	0	0	300	務める
    つとめる	0	0	1300	勤める
    さえぎる	0	0	500	遮る
    かんじ	0	0	300	感じ
    かんじ	0	0	800	漢字
    へんかん	0	0	300	変換
    けんさく	0	0	300	検索
    の	0	0	100	の
    せいど	0	0	300	制度
    せいど	0	0	800	精度
    かいせい	0	0	300	改正
    かくにん	0	0	300	確認
    はかる	0	0	300	図る
    はかる	0	0	800	測る
    はかい	0	0	300	破壊
    """.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)
    for (keys, expected) in [
        ("shikaiwotsutomeru", "司会を務める"),
        ("シカイヲツトメル", "司会を務める"),
        ("しかいをさえぎる", "視界を遮る"),
        ("ginkounitsutomeru", "銀行に勤める"),
        ("しかい", "視界"),
        ("kanjihenkannoseido", "漢字変換の精度"),
        ("けんさくのせいど", "検索の精度"),
        ("けんさくのせいどをかくにん", "検索の精度を確認"),
        ("せいどをかくにん", "制度を確認"),
        ("けんさくのせいどをはかる", "検索の精度を測る"),
        ("seidowohakaru", "精度を測る"),
        ("seidowohakai", "制度を破壊"),
        ("かんじ", "感じ"),
        ("せいど", "制度"),
    ] {
        let choices = engine.candidates(keys)
        #expect(choices.first?.text == expected)
        #expect(choices.first?.segments.map(\.raw).joined() == keys)
        #expect(engine.candidates(keys, limit: 1) == Array(choices.prefix(1)))
    }
    #expect(engine.candidates("kanjinohenkan", context: "こんな").first?.text == "感じの変換")
    #expect(engine.candidates("henkannoseido", context: "漢字").first?.text == "変換の精度")
    #expect(engine.candidates("seido", context: "測定の").first?.text == "精度")
    #expect(engine.candidates("hakaru", context: "精度を").first?.text == "測る")
    #expect(engine.candidates("seidowokaisei", context: "作業環境測定の").first?.text == "制度を改正")
    #expect(engine.candidates("noseido", context: "予測").first?.text == "の精度")
    #expect(engine.candidates("seido", context: "奨学金返還の").first?.text == "制度")
    let user = root.appending(path: "user.tsv")
    try "しかい\t歯科医\nかんじ\t幹事\nせいど\t制度\n".write(to: user, atomically: true, encoding: .utf8)
    let custom = try Engine(dictionary: file, userDictionary: user)
    #expect(custom.candidates("shikaiwotsutomeru").first?.text == "歯科医を務める")
    #expect(custom.candidates("kanjihenkannoseido").first?.text == "幹事変換の制度")
}
