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
        ("ohayougozaimasy", "おはようございます"),
        ("phayougozaimasu", "おはようございます"),
        ("ohayougozaimasj", "おはようございます"),
        ("obayougozaimasu", "おはようございます"),
        ("ohayougoaaimasu", "おはようございます"),
    ] {
        let engine = Engine()
        var regular = Composition(engine: engine)
        regular.handle(.text(raw))
        let original = regular.candidates.map(\.text)
        #expect(!original.contains(correction))
        for live in [false, true] {
            var session = Composition(engine: engine, live: live)
            for key in raw { session.handle(.text(String(key))) }
            let preview = session.marked
            let alternate = live && !original.contains(preview) ? preview : nil
            #expect(session.choices.isEmpty)
            #expect(session.handle(.space) == "")
            #expect(session.choices.first == original.first)
            #expect(session.choices.dropFirst().first == correction, "\(raw), live: \(live)")
            #expect(session.choices.dropFirst(2).filter { $0 != alternate } == Array(original.dropFirst()))
            if let alternate { #expect(session.choices.contains(alternate)) }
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
                "ohayougozaimasq", "ohayougozaimask", "ohayougozaimasn", "omayougozaimasu",
                "ohayougozaimasY", "phayougozaimasy", "ohayougozaimasyka", "aohayougozaimasy",
                "ohayougozaimassu", "ohayougozaimasui", "ohayougzoaimas",
                "kakninshimashitaka", "unrelated"] {
        session.restore(raw, undo: false)
        let ordinary = session.candidates
        session.restore(raw)
        #expect(session.candidates == ordinary, "\(raw)")
    }
}

@Test func greetingSuggestionsRequireTheWholePhrase() {
    for (text, english) in [
        ("おはようございます", "Good morning"), ("こんにちは。", "Hello."),
        ("ありがとうございます！", "Thank you very much!"), ("初めまして!", "Nice to meet you!"),
        ("もうしわけありません", "I'm sorry"),
    ] {
        let response = Response(greeting: text)
        #expect(response.suggestions == [english])
        #expect(response.translations.isEmpty)
    }
    for text in ["", "こんにち", "こんにちは？", "こんにちは！！", "こんにちは。今日は晴れです",
                 "皆さん、こんにちは", "こんにちは GitHub", "今日は何曜日ですか？"] {
        #expect(Response(greeting: text).suggestions.isEmpty)
    }
}

@Test func greetingStaysFirstWhenMoreSuggestionsArrive() {
    var response = Response(greeting: "こんにちは")
    for (text, added) in [("Hello", false), ("Hi", true), ("Hi", false), ("", false)] {
        #expect(response.appendSuggestion(text) == added)
    }
    #expect(response.suggestions == ["Hello", "Hi"])
}
