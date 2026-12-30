import Foundation
import Testing
import TirCore

@Test func usageCluesCanSkipOneModifier() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    try """
    いし	0	0	300	意思
    いし	0	0	500	石
    まど	0	0	300	窓
    を	0	0	300	を
    そっと	0	0	300	そっと
    つよく	0	0	300	強く
    しずかに	0	0	300	静かに
    また	0	0	300	また
    ひろう	0	0	300	ひろう
    ひろう	0	0	500	拾う
    しめる	0	0	300	占める
    しめる	0	0	500	閉める
    しめず	0	0	300	閉めず
    みず	0	0	300	水
    かくち	0	0	300	各地
    で	0	0	300	で
    たくさん	0	0	300	たくさん
    じしん	0	0	300	自信
    じしん	0	0	500	地震
    が	0	0	300	が
    ある	0	0	300	ある
    """.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)

    for (input, context, expected) in [
        ("ishiwosottohirou", "", "石をそっと拾う"),
        ("いしをつよくひろう", "", "石を強く拾う"),
        ("しずかにしめる", "窓を", "静かに閉める"),
        ("shizukanishimeru", "窓を", "静かに閉める"),
        ("shimeru", "窓を静かに", "閉める"),
        ("shimeru", "ドアをソット", "閉める"),
        ("いしをしずかにまたひろう", "", "意思を静かにまたひろう"),
        ("いしを、そっとひろう", "", "意思を、そっとひろう"),
        ("いしをそっとみずをひろう", "", "意思をそっと水をひろう"),
        ("いしをしめずそっとひろう", "", "意思を閉めずそっとひろう"),
        ("かくちでたくさんじしんがある", "", "各地でたくさん自信がある"),
        ("jishin", "かくちて\u{3099}", "地震"),
        ("jishinか\u{3099}hassei", "", "地震がはっせい"),
        ("jishinか\u{3099}sottohassei", "", "地震がそっとはっせい"),
    ] {
        let candidate = engine.candidates(input, context: context).first
        #expect(candidate?.text == expected)
        #expect(candidate?.segments.map(\.raw).joined() == input)
    }

    let user = root.appending(path: "user.tsv")
    try "いし\t意志\nひろう\tひろう\n".write(to: user, atomically: true, encoding: .utf8)
    let customized = try Engine(dictionary: file, userDictionary: user)
    #expect(customized.candidates("ishiwosottohirou").first?.text == "意志をそっとひろう")
}
