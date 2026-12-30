import Foundation
import Synchronization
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

@Test(arguments: [false, true])
func savedWholeInputPreferenceRecallsLaterPageBeforeIdleSearch(live: Bool) throws {
    let engine = Engine()
    let raw = "hashihashihashi"
    let firstPage = engine.candidates(raw, limit: Composition.pageSize)
    let preferred = try #require(engine.candidates(raw, limit: Composition.pageSize + 1).last)
    #expect(firstPage.count == Composition.pageSize)
    #expect(!firstPage.contains(where: { $0.text == preferred.text }))

    var session = Composition(engine: engine, live: live)
    session.preferences = [raw: [preferred.text: 100_000]]
    session.handle(.text(raw))
    if live { #expect(session.marked == preferred.text) }
    session.handle(.space)
    #expect(session.marked == preferred.text)
    #expect(session.choices.count == Composition.pageSize)
}

@Test func savedWholeInputPreferenceRespectsTiesAndExplicitCorrections() throws {
    let engine = Engine()
    let raw = "hashihashihashi"
    let choices = engine.candidates(raw, limit: Composition.searchLimit)
    let first = try #require(choices.first)
    let preferred = try #require(choices.dropFirst(Composition.pageSize).first(where: { $0.cost > first.cost }))

    var session = Composition(engine: engine)
    session.sessionLearning = true
    session.preferences = [raw: [preferred.text: preferred.cost - first.cost]]
    session.handle(.text(raw))
    session.handle(.space)
    #expect(session.marked == first.text)

    session.extend(choices, generation: session.generation)
    session.handle(.pageUp)
    let corrected = session.marked
    #expect(corrected != preferred.text)
    #expect(!choices.prefix(Composition.pageSize).contains(where: { $0.text == corrected }))
    #expect(session.handle(.enter) == corrected)

    session.preferences = [raw: [preferred.text: 100_000]]
    session.handle(.text(raw))
    session.handle(.space)
    #expect(session.marked == corrected)
    #expect(session.choices.contains(preferred.text))
    #expect(session.choices.count == Composition.pageSize)
}

private final class ReplayFixture: Converter {
    let count: Int
    private let requests = Mutex<[Int]>([])
    var limits: [Int] { requests.withLock { $0 } }

    init(count: Int = Composition.pageSize + 1) { self.count = count }

    func candidates(_ input: String, context: String, limit: Int) -> [Candidate] {
        requests.withLock { $0.append(limit) }
        return (0..<count).prefix(limit).map {
            Candidate(segments: [Segment(raw: input, text: "候補\($0)")], cost: $0 * 10)
        }
    }
}

@Test func replayMeasuresLearningPastTheFirstPage() throws {
    let example = try JSONDecoder().decode(Example.self, from: Data(#"{"raw":"kouho","text":"候補9"}"#.utf8))
    let samples = [example, example]
    let baselineEngine = ReplayFixture()
    let learningEngine = ReplayFixture()
    let baseline = Replay.measure(samples, engine: baselineEngine, learn: false)
    let learned = Replay.measure(samples, engine: learningEngine, learn: true)
    #expect(baselineEngine.limits == [Composition.pageSize, Composition.pageSize])
    #expect(learningEngine.limits == [Composition.pageSize, Composition.pageSize, Composition.searchLimit])
    #expect(baseline.misses == 2)
    #expect(learned.misses == 1)
    #expect(learned.corrections * 2 == baseline.corrections)
}

@Test(arguments: [
    (Composition.pageSize - 1, Composition.pageSize, "kouho", false),
    (Composition.pageSize + 1, 2, "kouho", false),
    (Composition.pageSize + 1, Composition.pageSize, "kouhoha", false),
    (Composition.searchLimit + 1, Composition.searchLimit, "kouho", true),
])
func replayOnlySearchesDeeperForMissingWholeInputPreferences(
    count: Int, preferred: Int, nextRaw: String, searchesDeeper: Bool
) throws {
    let data = Data("""
        [{"raw":"kouho","text":"候補\(preferred)"},{"raw":"\(nextRaw)","text":"候補\(preferred)"}]
        """.utf8)
    let samples = try JSONDecoder().decode([Example].self, from: data)
    let engine = ReplayFixture(count: count)
    let replay = Replay.measure(samples, engine: engine, learn: true)
    let firstPages = [Composition.pageSize, Composition.pageSize]
    #expect(engine.limits == firstPages + (searchesDeeper ? [Composition.searchLimit] : []))
    if searchesDeeper { #expect(replay.misses == 2) }
}
