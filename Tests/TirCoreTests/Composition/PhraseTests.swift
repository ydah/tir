import Foundation
import Testing
import TirCore

@Test func phraseChoicesKeepTheOriginalKeysAndConversion() {
    for (raw, correction) in [
        ("yoorshikuonegaishimasu", "よろしくお願いします"),
        ("ohayougzoaimasu", "おはようございます"),
        ("arigatougoziamasu", "ありがとうございます"),
        ("kakninshimashita", "確認しました"),
        ("otsukaresamaadesu", "お疲れ様です"),
        ("ohayougozaimasuu", "おはようございます"),
    ] {
        for live in [false, true] {
            var session = Composition(engine: Engine(), live: live)
            for key in raw { session.handle(.text(String(key))) }
            let original = session.candidates
            #expect(session.choices.isEmpty)
            #expect(!original.contains { $0.text == correction })
            #expect(session.handle(.space) == "")
            #expect(session.candidates.first == original.first)
            #expect(session.choices.dropFirst().first == correction, "\(raw), live: \(live)")
            #expect(session.candidates.dropFirst(2) == original.dropFirst())
            session.handle(.down)
            #expect(session.marked == correction)
            #expect(session.candidates[session.selected].segments.map(\.raw).joined() == raw)
            session.handle(.function(10))
            #expect(session.handle(.enter) == raw)
        }
    }
}

@Test func phraseChoicesRespectExactWordsAndSkipLearning() throws {
    let raw = "shochishimashita"
    let user = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: user) }
    try "しょちしました\t処置しました\n".write(to: user, atomically: true, encoding: .utf8)
    var session = Composition(engine: try Engine(dictionary: nil, userDictionary: user))
    session.sessionLearning = true
    session.handle(.text(raw))
    session.handle(.space)
    #expect(session.marked == "処置しました")
    #expect(session.handle(.text("2")) == "承知しました")

    let words = ["処置しました", "しょちしました", "承知しました"].map {
        Candidate(segments: [Segment(raw: raw, text: $0)], cost: 10)
    }
    session.handle(.text(raw))
    session.offer(words, generation: session.generation)
    session.handle(.space)
    #expect(session.candidates == words)
    #expect(session.handle(.text("3")) == "承知しました")
    session.handle(.text(raw))
    session.offer(words, generation: session.generation)
    session.handle(.space)
    #expect(session.marked == "承知しました")
}

@Test func phraseChoicesRequireOneTypoInAWholeLowercasePhrase() {
    var session = Composition(engine: Engine())
    for raw in ["ohayougozaimasu", "Ohayougzoaimasu", "ohayou_gozaimasu", "ohayougozaimasu2",
                "ohayougozaimasy", "ohayougozaimassu", "ohayougozaimasui", "ohayougzoaimas",
                "kakninshimashitaka", "unrelated"] {
        session.restore(raw, undo: false)
        let ordinary = session.candidates
        session.restore(raw)
        #expect(session.candidates == ordinary, "\(raw)")
    }
}
