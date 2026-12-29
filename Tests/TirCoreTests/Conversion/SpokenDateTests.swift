import Foundation
import Testing
import TirCore

@Test func spokenDates() {
    let engine = Engine()
    for (input, text) in [
        ("にせんにじゅうよねんにがつにじゅうくにち", "2024年2月29日"),
        ("にせんにじゅうよんねんしがつじゅうよっか", "2024年4月14日"),
        ("せんきゅうひゃくきゅうじゅうはちねんくがつにじゅうよっか", "1998年9月24日"),
        ("にせんねんいちがつついたち", "2000年1月1日"),
        ("ニガツニジュウキュウニチ", "2月29日"),
        ("hachigatsuhatsuka", "8月20日"),
    ] {
        let candidates = engine.candidates(input)
        #expect(candidates.first?.text == text)
        #expect(candidates.contains { $0.text == input })
    }
    let date = engine.candidates("gogatsumikkani").first?.segments.first
    #expect(date?.raw == "gogatsumikka")
    #expect(date?.text == "5月3日")
}

@Test func invalidDatesAndDurations() {
    let engine = Engine()
    for input in [
        "にせんにじゅうごねんにがつにじゅうくにち", "せんきゅうひゃくねんにがつにじゅうくにち",
        "しがつさんじゅういちにち", "じゅうさんがつふつか", "ごがついちにちかん",
        "あしたはごがつみっか", "gogatsumikka/file", "にせんねんねんごがつみっか",
    ] {
        #expect(!engine.candidates(input).contains { $0.text.contains("月") })
    }
}

@Test func userDateReading() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    try "ごがつみっか\t憲法記念日\n".write(to: url, atomically: true, encoding: .utf8)
    let engine = try Engine(dictionary: nil, userDictionary: url)
    #expect(engine.candidates("gogatsumikka").first?.text == "憲法記念日")
}

@Test func dateLikePathsRemainLiteral() {
    let engine = Engine()
    for raw in ["/2026/12/29", "2026//12/29", "2026/12/29/", "2025/2/29"] {
        #expect(engine.candidates(raw).map(\.text) == [raw])
    }
    #expect(engine.candidates("2024/2/29").map(\.text) == ["2024/2/29", "2024年2月29日"])
}
