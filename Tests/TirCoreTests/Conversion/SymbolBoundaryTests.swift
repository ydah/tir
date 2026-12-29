import Testing
import TirCore

@Test func convertsJapaneseAfterSymbols() {
    let engine = Engine()
    for (symbol, tail, expected) in [
        ("created_at", "dekaku", "で書く"),
        ("fetchData", "woyomu", "を読む"),
        ("saveFile", "woyomu", "を読む"),
        ("autoCommit", "wokaku", "を書く"),
        ("updateCache", "woyomu", "を読む"),
        ("queryBuilder", "karaかく", "から書く"),
        ("build_cache", "によむ", "に読む"),
        ("userMode", "wokaku", "を書く"),
        ("userMode", "hashigoto", "は仕事"),
        ("userMode", "noshigotowoyomu", "の仕事を読む"),
    ] {
        let raw = symbol + tail
        let candidates = engine.candidates(raw, limit: 128)
        #expect(candidates.first?.text == symbol + expected)
        #expect(candidates.first?.segments.first?.raw == symbol)
        #expect(candidates.contains { $0.text == raw })
        #expect(candidates.allSatisfy { $0.segments.map(\.raw).joined() == raw })
    }
}

@Test func keepsEnglishInsideSymbols() {
    let engine = Engine()
    for raw in [
        "task_name", "user_name", "net_worker", "myTaskID", "fetchData", "getUserName", "created_at",
        "data_model", "user_token", "macOS", "describeAnime", "userDate", "fetchDatawo123", "task_idwo,",
    ] {
        #expect(engine.candidates(raw).first?.text == raw)
    }
}
