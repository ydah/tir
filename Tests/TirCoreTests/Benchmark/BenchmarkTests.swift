import Foundation
import Testing
import TirCore

private struct Echo: Converter {
    func candidates(_ input: String, context: String, limit: Int) -> [Candidate] {
        if input == "missing" { return [] }
        return [context + input, "second"].map {
            Candidate(segments: [Segment(raw: input, text: $0)], cost: 0)
        }
    }
}

@Test func scoresFirstCandidateWithContextAndPerQuestionNormalization() throws {
    let dir = URL.temporaryDirectory.appending(path: UUID().uuidString)
    let data = dir.appending(path: "data")
    try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    try """
    [
        {"input":"ニ","context_text":"イチ","expected_output":["一二","イチニ"]},
        {"input":"Ａ","context_text":"","expected_output":["A"]},
        {"input":"first","context_text":"","expected_output":["second"]},
        {"input":"missing","context_text":"","expected_output":[""]}
    ]
    """.write(to: data.appending(path: "ajimee.json"), atomically: true, encoding: .utf8)
    try """
    [
        [{"reading":"Ａ","context":"one","answers":["oneA"]}],
        [{"reading":"2","context":"","answers":["3"]},{"reading":"B","context":"","answers":["Ｂ"]}]
    ]
    """.write(to: data.appending(path: "mck.json"), atomically: true, encoding: .utf8)
    let report = try Benchmark.run(directory: dir, engine: Echo())
    #expect(report.contains("AJIMEE-Bench 1/4 (25.00%) missing 1"))
    #expect(report.contains("MCK-Bench 2/3 (66.67%)"))
    #expect(report.contains("groups 1/2 (50.00%)"))
    for label in ["p50", "p95", "p99"] { #expect(report.contains(label)) }
}

@Test func rejectsEmptyAndInvalidData() throws {
    let dir = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: dir) }
    for contents in ["", "{}", "bad"] {
        try contents.write(to: dir.appending(path: "regression.jsonl"), atomically: true, encoding: .utf8)
        #expect(throws: (any Error).self) { try Benchmark.run(directory: dir, engine: Echo()) }
    }
}
