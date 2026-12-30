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

@Test func readingCorrectionsOnlySupplementWholeConversions() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dictionary.bin")
    let user = root.appending(path: "user.tsv")
    try "おどさん\t0\t0\t1000\t小戸山\n".write(
        to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "おどさん\t登録語\n".write(to: user, atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let original = try Engine(dictionary: file, userDictionary: user)
    try ("# word\terror\tcorrect\nお土産\tおどさん\tおみやげ\nお土産\tおどさん\tおみやげ\n"
         + "土産物\tおどさん\tみやげもの\n登録語\tおどさん\tとうろくご\n"
         + "星印\tほし\tほしじるし\n京都\tきょう\tきょうと\n").write(
        to: root.appending(path: "reading_correction.tsv"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: user)
    for raw in ["odosan", "おどさん", "オドサン"] {
        #expect(engine.lattice(raw) == original.lattice(raw))
        for live in [false, true] {
            var session = Composition(engine: engine, live: live)
            for key in raw { session.handle(.text(String(key))) }
            #expect(!session.candidates.contains { $0.text == "お土産" })
            session.handle(.space)
            #expect(session.choices.prefix(3) == ["登録語", "お土産", "土産物"])
            #expect(session.choices.filter { $0 == "お土産" }.count == 1)
            session.handle(.down)
            #expect(session.marked == "お土産")
            session.handle(.function(10))
            #expect(session.handle(.enter) == raw)
        }
    }
    var session = Composition(engine: engine)
    for raw in ["odosa", "odosanwo", "odoSan", "odosan.rb", "おどさんです", "\tおどさん"] {
        session.restore(raw)
        #expect(!session.choices.contains("お土産"))
        #expect(engine.lattice(raw) == original.lattice(raw))
    }
    session.restore("hoshi")
    #expect(session.choices.dropFirst().prefix(3) == ["☆", "★", "星印"])
    session.restore("kyou")
    #expect(session.choices.dropFirst(4).first == "京都")
    session.preferences = ["odosan": ["小戸山": 10000, "お土産": 20000]]
    session.restore("odosan")
    #expect(session.choices.prefix(2) == ["小戸山", "お土産"])

    let texts = ["登録語"] + (2...8).map { "候補\($0)" } + ["お土産", "土産物"]
    let words = texts.map {
        Candidate(segments: [Segment(raw: "odosan", text: $0)], cost: 0)
    }
    for early in [false, true] {
        var session = Composition(engine: engine)
        session.sessionLearning = true
        func open(early: Bool) {
            session.handle(.text("odosan"))
            session.offer(early ? words : Array(words.prefix(9)), generation: session.generation)
            session.handle(.space)
            if !early { session.extend(words, generation: session.generation) }
        }
        open(early: early)
        #expect(session.choices.prefix(3) == ["登録語", "土産物", "候補2"])
        #expect(session.choices.count == 10)
        #expect(session.choices.dropFirst(8) == ["お土産", "候補8"])
        #expect(session.handle(.text("2")) == "土産物")
        open(early: true)
        #expect(session.marked == "登録語")
        #expect(session.handle(.text("9")) == "お土産")
        open(early: true)
        #expect(session.marked == "お土産")
    }
}

@Test func readingCorrectionsAcceptUnquotedNasalSeparators() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dictionary.bin")
    let user = root.appending(path: "user.tsv")
    try ("まんねんなお\t0\t0\t1000\t万年直\n"
        + "しんにゅう\t0\t0\t1000\t侵入\n").write(
        to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "まんねんなお\tユーザー語\n".write(to: user, atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let original = try Engine(dictionary: file, userDictionary: user)
    try ("万年青\tまんねんあお\tおもと\n"
        + "親友\tしんゆう\tしんゆう\n"
        + "声援\tせんえん\tせいえん\n"
        + "千年紀\tせんねん\tせんねんき\n").write(
        to: root.appending(path: "reading_correction.tsv"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: user)
    for (raw, correction) in [("mannennao", "万年青"), ("shinnyuu", "親友")] {
        let offered = engine.candidates(raw, limit: Composition.searchLimit)
        for live in [false, true] {
            for delivery in 0...2 {
                var control = Composition(engine: original, live: live)
                var session = Composition(engine: engine, live: live)
                session.sessionLearning = true
                for key in raw {
                    control.handle(.text(String(key)))
                    session.handle(.text(String(key)))
                }
                if delivery == 1 {
                    control.offer(offered, generation: control.generation)
                    session.offer(offered, generation: session.generation)
                }
                #expect(session.marked == control.marked)
                control.handle(.space)
                session.handle(.space)
                if delivery == 2 { session.extend(offered, generation: session.generation) }
                #expect(session.choices.first == control.choices.first)
                #expect(session.choices.filter { $0 == correction }.count == 1)
                if let index = session.choices.prefix(Composition.pageSize).firstIndex(of: correction) {
                    #expect(session.handle(.text(String(index + 1))) == correction)
                    #expect(session.preferences.isEmpty)
                } else {
                    Issue.record("\(raw) is missing \(correction) on page one")
                }
            }
        }
    }
    for raw in ["mannennnao", "mannexnnao", "maNnennao", "mannen-nao", "mannennao.rb",
                "まんねんなお", "man'nennao", "まんねnnao"] {
        var session = Composition(engine: engine)
        session.restore(raw)
        #expect(!session.choices.contains("万年青"), "\(raw)")
    }
    var session = Composition(engine: engine)
    session.restore("sennen")
    #expect(session.choices.contains("千年紀"))
    #expect(!session.choices.contains("声援"))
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
