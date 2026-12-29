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
    """.write(to: directory.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: directory.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    let dictionary = directory.appending(path: "dictionary.bin")
    try Engine.buildDictionary(from: directory, to: dictionary)
    let engine = try Engine(dictionary: dictionary, userDictionary: nil)

    for (input, expected) in [
        ("ko-hi-", "コーヒー"),
        ("shochishimashita", "処置しました"),
        ("gitdecommit", "gitでcommit"),
        ("pythonwotsukau", "Pythonを使う"),
    ] {
        var session = Composition(engine: engine, live: true)
        for key in input { #expect(session.handle(.text(String(key))) == "") }
        #expect(session.marked == expected, "\(input)")
        #expect(session.handle(.enter) == expected, "\(input)")
    }

    var session = Composition(engine: engine, live: true)
    let unfinished = String(repeating: "k", count: 65)
    for key in unfinished { #expect(session.handle(.text(String(key))) == "") }
    #expect(session.raw == unfinished)
}
