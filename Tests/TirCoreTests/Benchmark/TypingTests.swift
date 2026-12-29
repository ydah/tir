import Foundation
import Testing
import TirCore

@Test(arguments: [false, true])
func scoresActualSpaceAndNumberKeys(live: Bool) {
    let engine = Engine()
    func score(_ keys: String, _ expected: [String]) -> TypingScore {
        var score = TypingScore()
        score.add(keys: keys, context: "", answers: expected, engine: engine, live: live)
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

@Test func liveTypingScoresAutomaticCommitsAndCorrections() throws {
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    let input = String(repeating: "neko", count: 16) + "hashi"
    let prefix = String(repeating: "猫", count: 16)
    try ["橋", "箸", "犬"].map {
        #"{"input":"\#(input)","context_text":"","expected_output":["\#(prefix)\#($0)"]}"#
    }.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)

    let score = try Benchmark.typing(files: [file], engine: Engine(), live: true)
    #expect(score.count == 3)
    #expect(score.correct == 1)
    #expect(score.characters == 3 * 17)
    #expect(score.corrections == 1 + 17 + input.count)
    #expect(score.misses == 1)
    #expect(score.unhandled == 0)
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
