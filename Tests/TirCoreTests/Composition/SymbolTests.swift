import Foundation
import Testing
import TirCore

@Test func symbolChoicesKeepTheFirstConversionAndSupportNumberKeys() {
    let engine = Engine()
    for live in [false, true] {
        for (raw, symbols) in [
            ("yajirushi", ["→", "←", "↑", "↓", "⇒", "⇔"]),
            ("hosi", ["☆", "★"]),
            ("emoji", ["😊", "👍", "🎉", "🙇", "👏"]),
        ] {
            var session = Composition(engine: engine, live: live)
            for key in raw { session.handle(.text(String(key))) }
            #expect(session.choices.isEmpty)
            session.handle(.space)
            #expect(session.choices.first == engine.candidates(raw).first?.text)
            #expect(session.choices.dropFirst().prefix(symbols.count) == symbols[...])
            #expect(session.handle(.text(String(symbols.count + 1))) == symbols.last)
        }
    }
}

@Test func symbolChoicesOnlyMatchAWholeReading() {
    var session = Composition(engine: Engine())
    for raw in ["yajiru", "hoshii", "hoshiwomiru", "emoji_test", "marui"] {
        session.restore(raw, undo: false)
        let ordinary = session.choices
        session.restore(raw)
        #expect(session.choices == ordinary)
    }
}

@Test func symbolChoicesRespectRegisteredSymbolsAndSkipLearning() throws {
    let user = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: user) }
    try "ほし\t★\nemoji\tEmoji\n".write(to: user, atomically: true, encoding: .utf8)
    var session = Composition(engine: try Engine(dictionary: nil, userDictionary: user))
    session.sessionLearning = true
    session.handle(.text("emoji"))
    #expect(session.handle(.space) == "Emoji ")
    session.handle(.text("hoshi"))
    session.handle(.space)
    #expect(session.choices.prefix(2) == ["★", "☆"])
    #expect(session.choices.filter { $0 == "★" }.count == 1)
    #expect(session.handle(.text("2")) == "☆")

    let words = ["★", "星", "☆"].map { Candidate(segments: [Segment(raw: "hoshi", text: $0)], cost: 0) }
    session.handle(.text("hoshi"))
    session.offer(words, generation: session.generation)
    session.handle(.space)
    #expect(session.choices == ["★", "☆", "星"])
}
