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
    かぜ	0	0	300	風
    かぜ	0	0	500	風邪
    すぐ	0	0	300	すぐ
    すぐ	0	1	250	直ぐ
    はやく	0	0	300	早く
    なおす	2	0	300	直す
    なおす	2	0	500	治す
    なおし	0	0	300	直し
    なおし	0	0	500	治し
    たい	0	0	300	たい
    かみ	0	0	300	神
    かみ	0	0	500	髪
    すこし	0	0	300	少し
    きる	0	0	300	切る
    み	0	0	300	見
    じ	0	0	300	時
    じ	0	0	500	字
    し\u{3099}	0	0	300	時
    し\u{3099}	0	0	500	字
    けす	0	0	300	消す
    みじか	0	0	300	身近
    みじかく	0	0	300	短く
    きった	0	0	300	切った
    """.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "3\n0\n0\n0\n0\n0\n200\n0\n0\n0\n".write(to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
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

    for (input, expected) in [
        ("kazewosugunaosu", "風邪をすぐ治す"),
        ("かぜをすぐなお", "風邪を直ぐなお"),
        ("かぜをすぐなおす", "風邪をすぐ治す"),
        ("カゼヲスグナオス", "風邪をすぐ治す"),
        ("kazewohayakunaoshitai", "風邪を早く治したい"),
        ("kamiwosukoshikiru", "髪を少し切る"),
        ("kamiwomijikakukitta", "髪を短く切った"),
    ] {
        #expect(engine.candidates(input).first?.text == expected)
        for idle in [false, true] {
            var session = Composition(engine: engine, live: true)
            for key in input {
                session.handle(.text(String(key)))
                if idle {
                    session.offer(engine.candidates(session.raw), generation: session.generation)
                }
            }
            #expect(session.marked == expected)
            #expect(session.handle(.enter) == expected)
        }
    }

    for reading in ["じ", "し\u{3099}"] {
        let input = reading + "をけす"
        var session = Composition(engine: engine)
        session.handle(.text(input))
        #expect(session.candidates.first?.text == "時を消す")

        session.context = "黒板の"
        session.handle(.backspace)
        session.handle(.text("す"))
        #expect(session.candidates.first?.text == "字を消す")
        #expect(session.candidates == engine.candidates(input, context: session.context))
    }

    let user = root.appending(path: "user.tsv")
    try "いし\t意志\nひろう\tひろう\n".write(to: user, atomically: true, encoding: .utf8)
    let customized = try Engine(dictionary: file, userDictionary: user)
    #expect(customized.candidates("ishiwosottohirou").first?.text == "意志をそっとひろう")
}
