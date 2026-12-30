import Foundation
import Testing
import TirCore

@Test func committedNounsKeepHomophoneCluesAfterParticles() throws {
    let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    try """
    かく	0	0	100	各
    かく	0	0	500	書く
    かく	0	0	500	描く
    かくした	0	0	150	隠した
    し	0	0	100	し
    こと	0	0	100	こと
    かい	0	0	100	回
    かい	0	0	500	書い
    た	0	0	100	た
    かいてい	0	0	100	改定
    かいてい	0	0	500	改訂
    する	0	0	100	する
    おっ	0	0	100	追っ
    おっ	0	0	500	負っ
    はかる	0	0	100	図る
    はかる	0	0	500	測る
    はかる	0	0	500	計る
    あく	0	0	100	悪
    あく	0	0	500	開く
    あく	0	0	500	空く
    """.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)

    for (context, input, expected) in [
        ("手紙を", "kaku", "書く"), ("地図を", "kaku", "描く"), ("", "kaku", "各"),
        ("日記を", "kaita", "書いた"), ("手紙を", "kakushita", "隠した"),
        ("日記を", "kakukoto", "書くこと"),
        ("説明書を", "kaiteisuru", "改訂する"), ("料金を", "kaiteisuru", "改定する"),
        ("責任を", "otta", "負った"), ("足跡を", "otta", "追った"),
        ("幅を", "hakaru", "測る"), ("時間を", "hakaru", "計る"),
        ("玄関が", "aku", "開く"), ("座席が", "aku", "空く"),
    ] {
        #expect(engine.candidates(input, context: context).first?.text == expected)
        for eager in [false, true] {
            var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: eager)
            session.context = context
            for key in input { session.handle(.text(String(key))) }
            #expect(session.handle(.enter) == expected)
        }
    }

    let user = root.appending(path: "user.tsv")
    try "かく\t独自語".write(to: user, atomically: true, encoding: .utf8)
    let customized = try Engine(dictionary: file, userDictionary: user)
    #expect(customized.candidates("kaku", context: "手紙を").first?.text == "独自語")
}
