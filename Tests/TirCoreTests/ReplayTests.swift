import Foundation
import Testing
import TirCore

private struct Fixed: Converter {
    func candidates(_ input: String, context: String, limit: Int) -> [Candidate] {
        ["橋", "箸"].map { Candidate(segments: [Segment(raw: input, text: $0)], cost: 100) }
    }
}

@Test func learnsOnlyFromEarlierExamples() throws {
    let data = Data(#"{"raw":"hashi","text":"箸","first":"橋"}"#.utf8)
    let entry = try JSONDecoder().decode(Example.self, from: data)
    let replay = Replay.measure([entry, entry], engine: Fixed(), learn: true)
    #expect(replay.corrections == 1)
    #expect(replay.perThousand == 500)
    #expect(Replay.measure([entry, entry], engine: Fixed(), learn: false).corrections == 2)
    #expect(replay.preferences == Replay.rebuild([entry, entry]))
}

@Test func ignoresUndoneCommits() throws {
    let data = Data(#"{"raw":"hashi","text":"箸","undone":true}"#.utf8)
    let entry = try JSONDecoder().decode(Example.self, from: data)
    #expect(Replay.rebuild([entry]).isEmpty)
}

@Test func neverAssistSensitiveInput() {
    let settings = Settings(excludedApps: ["test.passwords"])
    #expect(settings.allows("test.editor", secure: false, privateMode: false))
    #expect(!settings.allows("test.editor", secure: true, privateMode: false))
    #expect(!settings.allows("test.passwords", secure: false, privateMode: false))
    #expect(!settings.allows("test.editor", secure: false, privateMode: true))
    #expect(!settings.allows(nil, secure: false, privateMode: false))
}

@Test func segmentPreferencesAffectLongerInputs() {
    var session = Composition(engine: Engine())
    session.preferences = ["hashi": ["箸": 800]]
    session.handle(.text("hashiha"))
    session.handle(.space)
    #expect(session.marked == "箸は")
}
