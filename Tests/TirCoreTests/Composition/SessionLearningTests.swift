import Foundation
import Testing
import TirCore

private func open(_ composition: inout Composition, raw: String = "hashi", offered: [String] = []) {
    composition.handle(.text(raw))
    if !offered.isEmpty {
        let candidates = offered.map { Candidate(segments: [Segment(raw: raw, text: $0)], cost: 0) }
        composition.offer(candidates, generation: composition.generation)
    }
    composition.handle(.space)
}

@Test func sessionLearningIsOptInAndClearsOnDisable() throws {
    let settings = try JSONDecoder().decode(Settings.self, from: Data(#"{"sessionLearning":true}"#.utf8))
    var session = Composition(engine: Engine())
    #expect(!session.sessionLearning)
    open(&session)
    #expect(session.handle(.text("2")) == "箸")
    session.sessionLearning = settings.sessionLearning == true
    open(&session)
    #expect(session.marked == "橋")
    session.handle(.down)
    #expect(session.handle(.enter) == "箸")
    open(&session)
    #expect(session.marked == "箸")
    session.handle(.enter)
    session.sessionLearning = false
    session.sessionLearning = true
    open(&session)
    #expect(session.marked == "橋")
}

@Test func sessionLearningOnlyPromotesExistingExactMatches() {
    var session = Composition(engine: Engine())
    session.sessionLearning = true
    open(&session)
    session.handle(.text("2"))
    open(&session, raw: "hashiha")
    #expect(session.marked == "橋は")
    session.reset()
    open(&session, offered: ["端", "橋"])
    #expect(session.choices == ["端", "橋"])
    session.handle(.enter)
    open(&session, offered: ["端", "橋", "箸"])
    #expect(session.choices == ["箸", "端", "橋"])
}

@Test func sessionLearningIgnoresCancellationSuggestionsAndFunctionKeys() {
    var session = Composition(engine: Engine())
    session.sessionLearning = true
    open(&session)
    session.handle(.down)
    session.handle(.escape)
    session.handle(.enter)
    session.handle(.text("hashi"))
    session.suggest(["橋", "箸"], generation: session.generation)
    session.handle(.text("2"))
    open(&session)
    #expect(session.marked == "橋")
    session.handle(.function(7))
    session.handle(.enter)
    open(&session, offered: ["橋", "ハシ"])
    #expect(session.marked == "橋")
}

@Test func sessionLearningUndoRestoresPreviousChoiceAndSkipsProofreading() {
    var session = Composition(engine: Engine())
    session.sessionLearning = true
    open(&session)
    session.handle(.text("2"))
    session.restore("hashi")
    #expect(session.marked == "橋")
    session.handle(.text("2"))
    open(&session)
    #expect(session.handle(.text("2")) == "橋")
    session.restore("hashi")
    #expect(session.marked == "箸")
    session.handle(.text("2"))
    session.restore("hashi", undo: false)
    session.reset()
    open(&session)
    #expect(session.marked == "橋")
}

@Test func sessionLearningEvictsOldestCorrectionAndRespectsLiveRanking() {
    var session = Composition(engine: Engine(), live: true)
    session.sessionLearning = true
    for i in 0...32 {
        open(&session, raw: "hashi\(i)")
        #expect(session.handle(.text("2")) == "箸\(i)")
    }
    open(&session, raw: "hashi0", offered: ["橋0", "箸0"])
    #expect(session.marked == "橋0")
    session.reset()
    open(&session, raw: "hashi1", offered: ["橋1", "箸1"])
    #expect(session.marked == "箸1")
}

@Test func sessionLearningSkipsLongCorrections() {
    var session = Composition(engine: Engine())
    session.sessionLearning = true
    let long = String(repeating: "橋", count: 86)
    for (raw, choice) in [(long, "箸"), ("hashi", long)] {
        open(&session, raw: raw, offered: ["橋", choice])
        #expect(session.handle(.text("2")) == choice)
        open(&session, raw: raw, offered: ["橋", choice])
        #expect(session.marked == "橋")
        session.reset()
    }
}

@Test func sessionLearningCancelUndoRespectsPrivacyChanges() {
    var session = Composition(engine: Engine())
    session.sessionLearning = true
    open(&session)
    session.handle(.text("2"))
    session.restore("hashi")
    session.cancelRestore()
    open(&session)
    #expect(session.marked == "箸")
    session.handle(.enter)
    session.restore("hashi")
    #expect(session.marked == "箸")
    session.handle(.text("3"))
    session.restore("hashi")
    session.sessionLearning = false
    session.sessionLearning = true
    session.cancelRestore()
    open(&session)
    #expect(session.marked == "橋")
}

@Test func sessionLearningRecallsLaterPagesBeforeIdleSearch() throws {
    let engine = Engine()
    let raw = "hashihashihashi"
    var session = Composition(engine: engine)
    session.sessionLearning = true
    open(&session, raw: raw)
    #expect(session.choices.count == 9)
    session.extend(engine.candidates(raw, limit: Composition.searchLimit), generation: session.generation)
    #expect(session.choices.count == 72)
    let recalled = try #require(session.choices.dropFirst(63).first)
    session.handle(.pageUp)
    #expect(session.handle(.enter) == recalled)
    open(&session, raw: raw)
    #expect(session.marked == recalled)
    #expect(session.choices.count == 9)
}

private enum Personalization: CaseIterable {
    case learned, saved, offered
}

@Test(arguments: Personalization.allCases, [true, false])
private func privacyResetRefreshesUnchosenInput(_ personalization: Personalization, live: Bool) {
    let offered = Candidate(segments: [Segment(raw: "hashi", text: "箸")], cost: 0)
    func draft() -> Composition {
        var session = Composition(engine: Engine(), live: live)
        switch personalization {
        case .learned:
            session.sessionLearning = true
            open(&session)
            #expect(session.handle(.text("2")) == "箸")
        case .saved:
            session.preferences = ["hashi": ["箸": 10_000]]
        case .offered:
            break
        }
        session.handle(.text("hashi"))
        if personalization == .offered {
            session.offer([offered], generation: session.generation)
        }
        return session
    }

    var entering = draft()
    if live { #expect(entering.marked == "箸") }
    _ = entering.discardPersonalization()
    #expect(entering.raw == "hashi")
    #expect(entering.marked == (live ? "橋" : "はし"))
    #expect(entering.handle(.enter) == (live ? "橋" : "はし"))

    var choosing = draft()
    let generation = choosing.generation
    _ = choosing.discardPersonalization()
    choosing.offer([offered], generation: generation)
    #expect(choosing.handle(.space) == "")
    #expect(choosing.choices.first == "橋")
}

@Test func privacyResetDropsSurroundingContext() throws {
    let engine = try previewEngine("""
    かてい	0	0	300	仮定
    かてい	0	0	500	家庭
    """)
    var session = Composition(engine: engine, live: true)
    session.context = "新しい家庭が隣へ越してきた。"
    session.handle(.text("katei"))
    #expect(session.marked == "家庭")
    _ = session.discardPersonalization()
    #expect(session.handle(.enter) == "仮定")
}

@Test func privacyResetPreservesSelectedCandidatesLiteralConversionAndKeyEdits() {
    var session = Composition(engine: Engine(), live: true)
    open(&session)
    session.handle(.down)
    _ = session.discardPersonalization()
    #expect(session.handle(.enter) == "箸")

    session.handle(.text("hashi"))
    session.handle(.function(10))
    _ = session.discardPersonalization()
    #expect(session.handle(.enter) == "hashi")

    session.handle(.text("xhashi"))
    session.handle(.start)
    session.handle(.forwardDelete)
    _ = session.discardPersonalization()
    #expect(session.marked == "hashi")
    #expect(session.editCaret == 0)
    #expect(session.handle(.enter) == "橋")
}
