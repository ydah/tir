import Testing
import TirCore

@Test(arguments: [Key.space, .up, .down], [false, true])
func openingLiveChoicesReconsidersUncommittedInput(key: Key, rerankedPreview: Bool) {
    var session = Composition(engine: Engine(), live: true)
    for character in "swiftdekaihatsu" { session.handle(.text(String(character))) }
    if rerankedPreview {
        session.offer(session.candidates, generation: session.generation, rerankingPreview: true)
    }
    let preview = session.marked
    var direct = session
    #expect(direct.handle(.enter) == preview)

    #expect(session.handle(key) == "")
    #expect(session.choices.first == "Swiftで開発")
    #expect(session.choices.contains(preview))
    #expect(session.handle(.enter) == "Swiftで開発")
}

@Test(arguments: [false, true])
func liveSpaceAfterEnglishCommitsAndInsertsASpace(heldPrefix: Bool) {
    var session = Composition(engine: Engine(), live: true)
    session.handle(.text("pyth"))
    if heldPrefix {
        let preview = Candidate(segments: [
            Segment(raw: "p", text: "ぴ"), Segment(raw: "y", text: "ぃ"), Segment(raw: "th", text: "th"),
        ], cost: 0)
        session.offer([preview], generation: session.generation)
    }
    for character in "on" { session.handle(.text(String(character))) }
    if heldPrefix { #expect(session.marked.hasPrefix("ぴ")) }
    #expect(session.handle(.space) == "Python ")
    #expect(session.choices.isEmpty)
}

@Test func openingLiveChoicesUsesFullOffersWhileThePreviewKeepsItsPrefix() {
    var session = Composition(engine: Engine(), live: true)
    session.handle(.text("abc"))
    let preview = Candidate(segments: [
        Segment(raw: "a", text: "亜"), Segment(raw: "b", text: "美"), Segment(raw: "c", text: "氏"),
    ], cost: 0)
    session.offer([preview], generation: session.generation)
    let full = Candidate(segments: [Segment(raw: "abc", text: "阿部氏")], cost: 0)
    session.offer([full, preview], generation: session.generation)
    #expect(session.marked == "亜美氏")
    #expect(session.handle(.space) == "")
    #expect(session.choices == ["阿部氏", "亜美氏"])
}
