import Foundation
import Testing
import TirCore

@Test func scoresActualSpaceAndNumberKeys() {
    let engine = Engine()
    func score(_ keys: String, _ expected: [String]) -> TypingScore {
        var score = TypingScore()
        score.add(keys: keys, context: "", answers: expected, engine: engine)
        return score
    }
    #expect(score("kyou", ["今日"]).corrections == 0)
    #expect(score("kyou", ["京"]).corrections == 1)
    #expect(score("kyou", ["京", "今日"]).corrections == 0)
    #expect(score("kyou", ["未登録"]).misses == 1)
    #expect(score("kyou", ["未登録"]).corrections == 6)
    #expect(score("github", ["GitHub"]).corrections == 1)
    #expect(score("github", ["GitHub "]).correct == 1)
}

@Test func rejectsUnreplayableExamples() throws {
    let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    for row in ["", #"{"input":"あ","context_text":"","expected_output":["あ"]}"#,
                #"{"input":"a","context_text":"","expected_output":[]}"#] {
        try row.write(to: file, atomically: true, encoding: .utf8)
        #expect(throws: CocoaError.self) { try Benchmark.typing(files: [file], engine: Engine()) }
    }
}
