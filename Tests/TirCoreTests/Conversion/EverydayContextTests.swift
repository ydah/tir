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
    ] {
        let choices = engine.candidates(input)
        #expect(choices.first?.text == expected)
        #expect(choices.first?.segments.map(\.raw).joined() == input)
        #expect(engine.candidates(input, limit: 1) == Array(choices.prefix(1)))
    }

    let user = root.appending(path: "user.tsv")
    try "しよう\t試用\nかど\t門\nわたり\tわたり\nは\t葉\n".write(to: user, atomically: true, encoding: .utf8)
    let customized = try Engine(dictionary: file, userDictionary: user)
    #expect(customized.candidates("naninishiyou").first?.text == "何に試用")
    #expect(customized.candidates("kadodehidarinimagatta").first?.text == "門で左に曲がった")
    #expect(customized.candidates("oudanhodouwowatarimashita").first?.text == "横断歩道をわたりました")
    #expect(customized.candidates("hagaitakatta").first?.text == "葉が痛かった")
}
