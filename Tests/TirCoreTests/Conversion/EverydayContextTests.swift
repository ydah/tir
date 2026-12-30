import Foundation
import Testing
import TirCore

@Test func everydayWordChoiceUsesLocalCollocations() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    try """
    あさごはん	0	1	300	朝ごはん
    なに	0	0	300	何
    うどん	0	0	300	うどん
    ぎょうむ	0	0	300	業務
    は	0	0	300	葉
    は	2	0	350	は
    は	0	0	550	歯
    に	0	0	300	に
    しよ	0	0	150	しよ
    う	0	0	200	う
    しよう	0	0	50	使用
    する	0	0	300	する
    かど	0	0	300	門
    かど	0	0	500	角
    を	0	0	300	を
    で	0	0	300	で
    ひだり	0	0	300	左
    まがった	0	0	300	曲がった
    あけた	0	0	300	開けた
    おうだんほどう	0	0	300	横断歩道
    わたり	0	0	300	わたり
    わたり	0	0	500	渡り
    ました	0	0	300	ました
    が	0	0	300	が
    いたかった	0	0	300	痛かった
    おちた	0	0	300	落ちた
    でんわ	0	0	300	電話
    し	0	0	300	し
    たり	0	0	300	たり
    なか	0	0	300	中
    なか	0	0	500	仲
    です	0	0	300	です
    で	0	0	300	で
    じく	0	0	300	軸
    ふれ	0	0	300	触れ
    ふれ	0	0	500	振れ
    まわる	0	0	300	まわる
    まわる	0	0	500	回る
    て	0	0	300	て
    ほんじつ	0	0	300	本日
    ほん	0	0	300	本
    もっ	0	0	300	持っ
    もっ	0	0	500	もっ
    かえる	0	0	300	帰る
    かみ	0	0	300	神
    かみ	0	0	500	紙
    かみ	0	0	500	髪
    みじかく	0	0	300	短く
    きった	0	0	300	切った
    え	0	0	300	絵
    かいた	0	0	300	描いた
    まえがみ	0	0	300	前髪
    さとう	0	0	300	砂糖
    とかす	0	0	300	溶かす
    とかす	0	0	500	とかす
    かぜ	0	0	300	風
    かぜ	0	0	500	風邪
    しよう	0	0	500	私用
    しよう	0	0	500	仕様
    しごと	0	0	300	仕事
    やすんだ	0	0	300	休んだ
    へんこう	0	0	300	変更
    かくにん	0	0	300	確認
    やくぶつ	0	0	300	薬物
    げんこう	0	0	300	原稿
    きほん	0	0	300	基本
    はな	0	0	300	花
    ちった	0	0	300	散った
    がっこう	0	0	300	学校
    の	0	0	300	の
    こうか	0	0	300	効果
    こうか	0	0	500	校歌
    いっしょに	0	0	300	一緒に
    うたう	0	0	300	謳う
    うたう	0	0	500	歌う
    うたがう	0	0	300	疑う
    ようじ	0	0	300	幼児
    ようじ	0	0	500	用事
    すむ	0	0	300	住む
    すむ	0	0	500	済む
    まち	0	0	300	町
    すん	0	0	300	住ん
    すん	0	0	500	済ん
    だ	0	0	300	だ
    でいる	0	0	300	でいる
    ある	0	0	300	ある
    あるく	0	0	300	歩く
    ので	0	0	300	ので
    ゆか	0	0	300	床
    ふえ	0	0	300	笛
    ふい	0	0	300	吹い
    ふい	0	0	500	拭い
    ふき	0	0	300	拭き
    ふき	0	0	500	吹き
    きかい	0	0	300	機会
    きかい	0	0	500	機械
    とまった	0	0	300	止まった
    きのう	0	0	300	機能
    きのう	0	0	500	昨日
    より	0	0	300	より
    もんだい	0	0	300	問題
    むずかしい	0	0	300	難しい
    せいのう	0	0	300	性能
    ほか	0	0	300	他
    すくない	0	0	300	少ない
    す	0	0	300	巣
    はる	0	0	300	貼る
    はる	0	0	500	張る
    """.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "3\n0\n0\n100\n100\n0\n0\n0\n0\n0\n".write(
        to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)

    for (input, expected) in [
        ("naninishiyou", "何にしよう"),
        ("あさごはんはうどんにしよう", "朝ごはんはうどんにしよう"),
        ("gyoumunishiyou", "業務に使用"),
        ("gyoumunishiyousuru", "業務に使用する"),
        ("kadodehidarinimagatta", "角で左に曲がった"),
        ("kadowoaketa", "門を開けた"),
        ("oudanhodouwowatarimashita", "横断歩道を渡りました"),
        ("hagaitakatta", "歯が痛かった"),
        ("hagaochita", "葉が落ちた"),
        ("でんわしたりするなかです", "電話したりする仲です"),
        ("でんわしたりするなかで", "電話したりする中で"),
        ("じくがふれまわる", "軸が振れ回る"),
        ("じくがふれて", "軸が触れて"),
        ("honjitsuwomotte", "本日をもって"),
        ("ほんをもってかえる", "本を持って帰る"),
        ("kamiwomijikakukitta", "髪を短く切った"),
        ("かみにえをかいた", "紙に絵を描いた"),
        ("maegamiwotokasu", "前髪をとかす"),
        ("satouwotokasu", "砂糖を溶かす"),
        ("kazedeshigotowoyasunda", "風邪で仕事を休んだ"),
        ("かぜではながちった", "風で花が散った"),
        ("shiyoudeshigotowoyasunda", "私用で仕事を休んだ"),
        ("しようをへんこうする", "仕様を変更する"),
        ("shiyouwokakuninsuru", "使用を確認する"),
        ("きほんしようをかくにんする", "基本仕様を確認する"),
        ("やくぶつのしようをかくにんする", "薬物の使用を確認する"),
        ("げんこうのしようをかくにんする", "原稿の使用を確認する"),
        ("gakkounokoukawoutau", "学校の校歌を歌う"),
        ("こうかをいっしょにうたう", "校歌を一緒に歌う"),
        ("koukawoutau", "効果を謳う"),
        ("gakkounokoukawoutagau", "学校の効果を疑う"),
        ("こうかをいっしょにうたがう", "効果を一緒に疑う"),
        ("youjigasunda", "用事が済んだ"),
        ("youjigasumu", "用事が済む"),
        ("ようじがすむまち", "幼児が住む町"),
        ("ようじがすんだまち", "幼児が住んだ町"),
        ("ようじがすんでいる", "幼児が住んでいる"),
        ("youjigaaru", "用事がある"),
        ("youjigaarunode", "用事があるので"),
        ("ようじがあるく", "幼児が歩く"),
        ("yukawofuite", "床を拭いて"),
        ("ふえをふいて", "笛を吹いて"),
        ("kikaigatomatta", "機械が止まった"),
        ("きかいがある", "機会がある"),
        ("kinouyorimondaigamuzukashii", "昨日より問題が難しい"),
        ("きのうよりせいのう", "機能より性能"),
        ("hokanokinouyorimondaigasukunai", "他の機能より問題が少ない"),
    ] {
        let choices = engine.candidates(input)
        #expect(choices.first?.text == expected)
        #expect(choices.first?.segments.map(\.raw).joined() == input)
        #expect(engine.candidates(input, limit: 1) == Array(choices.prefix(1)))
    }

    #expect(engine.candidates("shiyouwokakunin", context: "設計").first?.text == "仕様を確認")
    #expect(engine.candidates("shiyouwokakunin", context: "禁止薬物、").first?.text == "使用を確認")
    #expect(engine.candidates("fukimashita", context: "笛を").first?.text == "吹きました")
    #expect(engine.candidates("fukimashita", context: "机を").first?.text == "拭きました")
    #expect(engine.candidates("koukawoutau", context: "卒業式で").first?.text == "校歌を歌う")
    #expect(engine.candidates("suwoharu", context: "クモが").first?.text == "巣を張る")
    #expect(engine.candidates("haru", context: "シールを").first?.text == "貼る")

    var session = Composition(engine: engine, live: true, autoCommit: false)
    session.handle(.text("kado"))
    session.handle(.text("dehidarinimagatta"))
    #expect(session.candidates.first?.text == "角で左に曲がった")
    for _ in "dehidarinimagatta" { session.handle(.backspace) }
    session.handle(.text("woaketa"))
    #expect(session.candidates.first?.text == "門を開けた")

    let user = root.appending(path: "user.tsv")
    try "しよう\t試用\nかど\t門\nわたり\tわたり\nは\t葉\n".write(to: user, atomically: true, encoding: .utf8)
    let customized = try Engine(dictionary: file, userDictionary: user)
    #expect(customized.candidates("naninishiyou").first?.text == "何に試用")
    #expect(customized.candidates("shiyouwohenkousuru").first?.text == "試用を変更する")
    #expect(customized.candidates("kadodehidarinimagatta").first?.text == "門で左に曲がった")
    #expect(customized.candidates("oudanhodouwowatarimashita").first?.text == "横断歩道をわたりました")
    #expect(customized.candidates("hagaitakatta").first?.text == "葉が痛かった")
}

@Test func waitingAfterATimeUsesTheVerbAtAClauseBoundary() throws {
    let engine = try previewEngine("""
    あさって	0	0	300	明後日
    こんや	0	0	300	今夜
    さんぷん	0	0	300	三分
    らいしゅう	0	0	300	来週
    ここ	0	0	300	ここ
    に	0	0	300	に
    ふん	0	0	300	分
    まつ	0	0	300	末
    まつ	0	0	900	待つ
    まつね	0	0	400	松根
    まつのき	0	0	300	松の木
    まつもと	0	0	300	松本
    ふんまつ	0	0	300	粉末
    ね	0	0	300	ね
    よ	0	0	300	よ
    """)
    for (input, context, expected) in [
        ("asattematsu", "", "明後日待つ"),
        ("asattematsuyo-", "", "明後日待つよー"),
        ("こんやまつね", "", "今夜待つね"),
        ("こんやまつねぇ", "", "今夜待つねぇ"),
        ("sanpunmatsuyo", "", "三分待つよ"),
        ("matsune", "今夜", "待つね"),
        ("matsune", "", "松根"),
        ("らいしゅうまつ", "", "来週末"),
        ("あさってまつもと", "", "明後日松本"),
        ("こんやまつのき", "", "今夜松の木"),
        ("ふんまつ", "", "粉末"),
        ("ここにふんまつね", "", "ここに粉末ね"),
    ] {
        #expect(engine.candidates(input, context: context).first?.text == expected, Comment(rawValue: input))
    }
}
