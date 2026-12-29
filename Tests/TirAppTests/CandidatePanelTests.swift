import AppKit
import Testing
import TirCore
@testable import tir

@MainActor private func labels(_ session: Composition) -> [NSTextField] {
    CandidatePanel.rows(session, width: 320, notes: [:], original: nil)
        .arrangedSubviews.compactMap { $0 as? NSTextField }
}

@Test @MainActor func generatedChoicesUsePageLocalNumbers() throws {
    for (raw, lastPage) in [
        ("ohayougzoaimasu", ["1   候補9"]),
        ("1234", ["1   候補7", "2   候補8", "3   候補9"]),
    ] {
        var session = Composition(engine: Engine())
        session.handle(.text(raw))
        let words = (1...9).map { Candidate(segments: [Segment(raw: raw, text: "候補\($0)")], cost: 0) }
        session.offer(words, generation: session.generation)
        session.handle(.space)
        try #require(session.choices.count == 9 + lastPage.count)
        #expect(labels(session).last?.stringValue == "1 / 2")
        session.handle(.pageDown)
        let page = labels(session)
        #expect(page.map(\.stringValue) == lastPage + ["2 / 2"])
        #expect(page.last?.accessibilityLabel() == "全2ページ中2ページ目")
        #expect(session.handle(.text(String(lastPage.count))) == "候補9")
    }
}

@Test @MainActor func extendingChoicesOnlyAddsThePageIndicator() {
    var session = Composition(engine: Engine())
    session.handle(.text("ka"))
    session.suggest((1...9).map { "候補\($0)" }, generation: session.generation)
    let first = labels(session).map(\.stringValue)
    #expect(first.count == 9)
    let more = (10...19).map { Candidate(segments: [Segment(raw: "ka", text: "候補\($0)")], cost: 0) }
    session.extend(more, generation: session.generation)
    #expect(labels(session).map(\.stringValue) == first + ["1 / 3"])
    #expect(session.selected == 0)
    #expect(session.marked == "候補1")
}

@Test @MainActor func longChoicesFitANarrowScreen() {
    var session = Composition(engine: Engine())
    session.handle(.text("ka"))
    session.suggest(Array(repeating: String(repeating: "候補", count: 80), count: 10), generation: session.generation)
    let size = CandidatePanel.rows(session, width: 320, notes: [:], original: nil).fittingSize
    #expect(size.width > 0 && size.width <= 320)
    #expect(size.height > 0 && size.height <= 240)
}
