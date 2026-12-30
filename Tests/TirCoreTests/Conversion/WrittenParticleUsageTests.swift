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
    かこう	0	0	150	加工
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
    かた	0	0	100	方
    かた	0	0	1045	型
    かたち	0	0	150	形
    こうど	0	0	100	高度
    こーど	0	0	200	コード
    こうどく	0	0	150	購読
    """.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)

    for (context, input, expected) in [
        ("手紙を", "kaku", "書く"), ("地図を", "kaku", "描く"), ("", "kaku", "各"),
        ("日記を", "kaita", "書いた"), ("手紙を", "kakushita", "隠した"),
        ("日記を", "kakukoto", "書くこと"),
        ("Swiftで", "kaku", "書く"), ("JavaScriptで", "kaku", "書く"),
        ("実装はTypeScriptで", "kaku", "書く"), ("Markdownで", "kaku", "書く"),
        ("Goで", "kaku", "書く"), ("Javaで", "kaku", "書く"),
        ("HTMLで", "kakukoto", "書くこと"), ("CSSで", "kaita", "書いた"),
        ("Swiftで", "kakushita", "隠した"), ("Swiftで", "kakou", "加工"),
        ("TokyoGoで", "kaku", "各"), ("Logoで", "kaku", "各"), ("Hugoで", "kaku", "各"),
        ("NotJavaで", "kaku", "各"), ("_Goで", "kaku", "各"),
        ("Swiftの", "kaku", "各"), ("自宅で", "kaku", "各"),
        ("Swiftの", "kata", "型"), ("JavaScriptの", "kata", "型"), ("Rubyの", "koudo", "コード"),
        ("Swiftの", "kata?!", "型?!"), ("Rubyの", "koudo!", "コード!"),
        ("Swiftの", "katachi", "形"), ("Rubyの", "koudoku", "購読"), ("Rubyの", "こうど", "高度"),
        ("Hugoの", "kata", "方"), ("NotJavaの", "koudo", "高度"), ("Rubyで", "koudo", "高度"),
        ("Markdownの", "kata", "方"), ("HTMLの", "koudo", "高度"), ("CSSの", "koudo", "高度"),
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
    try "かく\t独自語\nかた\t別の型\nこうど\t別のコード".write(to: user, atomically: true, encoding: .utf8)
    let customized = try Engine(dictionary: file, userDictionary: user)
    #expect(customized.candidates("kaku", context: "手紙を").first?.text == "独自語")
    #expect(customized.candidates("kaku", context: "Swiftで").first?.text == "独自語")

    #expect(customized.candidates("kata", context: "Swiftの").first?.text == "別の型")
    #expect(customized.candidates("koudo", context: "Rubyの").first?.text == "別のコード")

    var learned = Composition(engine: engine, live: true)
    learned.context = "Swiftで"
    learned.preferences = ["kaku": ["各": 800]]
    learned.handle(.text("kaku"))
    #expect(learned.handle(.enter) == "各")

    learned.context = "Swiftの"
    learned.preferences = ["kata": ["方": 800]]
    learned.handle(.text("kata"))
    #expect(learned.handle(.enter) == "方")

    learned.context = "Swiftの"
    learned.handle(.text("kata?"))
    #expect(learned.handle(.enter) == "方?")
}
