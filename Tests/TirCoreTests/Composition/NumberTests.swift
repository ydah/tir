import Testing
import TirCore

@Test func numericPunctuationSurvivesTypingAndConversion() {
    for live in [false, true] {
        for raw in ["3.14", "-1234.50", "1,234.50", "090-1234-5678", "192.168.1.1", "v1.2.3", "2026-12-30"] {
            var session = Composition(engine: Engine(), live: live)
            for key in raw { session.handle(.text(String(key))) }
            #expect(session.marked == raw, "\(raw), live: \(live)")
            #expect(session.handle(.enter) == raw)
            for key in raw { session.handle(.text(String(key))) }
            #expect(session.handle(.space) == "")
            #expect(session.handle(.enter) == raw)
        }
    }
}

@Test func numericPunctuationKeepsJapaneseReadings() {
    let engine = Engine()
    for (raw, reading) in [
        ("3.14desu.", "3.14です。"), ("1,234.50en", "1,234.50えん"),
        ("ko-hi-,ne.", "こーひー、ね。"), ("3,ne.", "3、ね。"), ("3.", "3。"), ("3-", "3ー"),
        ("a-1", "あー1"), (".1", "。1"), ("1,２", "1、２"), ("２.1", "２。1"),
    ] {
        #expect(engine.reading(raw) == reading)
        var session = Composition(engine: engine)
        for key in raw { session.handle(.text(String(key))) }
        #expect(session.handle(.enter) == reading)
    }
    for live in [false, true] {
        var session = Composition(engine: engine, live: live)
        for key in "3.14desu" { session.handle(.text(String(key))) }
        session.handle(.space)
        #expect(session.handle(.enter) == "3.14です")
    }
}

@Test(arguments: [false, true], [false, true])
func numericTimesKeepFollowingParticles(live: Bool, idle: Bool) {
    let engine = Engine()
    for (raw, expected) in [
        ("12:30kara", "12:30から"), ("9:05ni", "9:05に"), ("07:00madeni", "07:00までに"),
        ("12:30niiku", "12:30に行く"), ("8:15desu.", "8:15です。"), ("23:59までni", "23:59までに"),
        ("9:00niatsumaru", "9:00に集まる"), ("9:00niowaru", "9:00におわる"),
        ("8:45karakaigi", "8:45から会議"), ("10:00denaosu", "10:00で直す"),
        ("12:30wosugita", "12:30をすぎた"), ("8:05ga", "8:05が"), ("8:05he", "8:05へ"),
        ("8:05mo", "8:05も"), ("8:05tonatta", "8:05となった"), ("8:05node", "8:05ので"),
        ("8:05のおん", "8:05のおん"),
        ("8:05goro", "8:05ごろ"), ("8:05goroni", "8:05ごろに"), ("08:05mae", "08:05前"),
        ("8:05gorokarakaigi", "8:05ごろから会議"), ("8:05suginiatsumaru", "8:05過ぎに集まる"),
        ("8:05maeni.", "8:05前に。"), ("8:05sugi", "8:05過ぎ"), ("8:05すぎから", "8:05過ぎから"),
        ("8:05goroniiku.", "8:05ごろに行く。"),
    ] {
        #expect(engine.candidates(raw).first?.text == expected)
        var session = Composition(engine: engine, live: live, autoCommit: true, eagerPreviewCandidates: idle)
        for key in raw {
            session.handle(.text(String(key)))
            if idle { session.offer(engine.candidates(session.raw), generation: session.generation) }
        }
        if live { #expect(session.marked == expected) }
        var entered = session
        #expect(entered.handle(.enter) == (live ? expected : engine.reading(raw)))
        #expect(session.handle(.space) == "")
        var literal = session
        literal.handle(.function(10))
        #expect(literal.handle(.enter) == raw)
        #expect(session.handle(.enter) == expected)
    }
}

@Test(arguments: [false, true])
func numericTimesKeepJapanesePreviewBeforeLastVowel(idle: Bool) throws {
    let engine = try previewEngine("""
    を	0	0	100	を
    きじゅん	0	0	100	基準
    に	0	0	100	に
    す	0	0	100	す
    する	0	0	100	する
    """)
    var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: idle)
    for (keys, expected) in [("8:05wokijunnisu", "8:05を基準にす"), ("r", "8:05を基準にすr"), ("u", "8:05を基準にする")] {
        for key in keys {
            session.handle(.text(String(key)))
            if idle { session.offer(engine.candidates(session.raw), generation: session.generation) }
        }
        #expect(session.marked == expected)
    }
}

@Test func numericTimesDoNotSplitLiteralTokens() {
    let engine = Engine()
    for raw in ["8:05", "12:00:10kara", "24:00ni", "9:65made", "1:200ni", "1:3ni", "１２:３０ni",
                "7:05maegami", "7:05sugimoto", "7:05goroutine", "7:05SUGI", "7:05goroni-foo",
                "24:05goro", "7:60mae", "7:05maeda", "7:05sugita", "7:05gorogoro", "7:05goro.md",
                "localhost:8080", "https://host:12:30kara", "7:05AM", "7:05mode", "7:05Ni", "7:05ni.md",
                "7:05ni.go", "7:05kara@a.jp", "7:05ni/", "7:05kara10:30made", "7:05-8:05"] {
        #expect(engine.candidates(raw).map(\.text) == [raw], "\(raw)")
    }
}

@Test(arguments: [false, true], [false, true])
func numericTimesKeepLatinSuffixesLiteral(live: Bool, idle: Bool) throws {
    let engine = try previewEngine("""
    の	0	0	100	の
    のち	0	0	100	後
    お	0	0	100	お
    おん	0	0	100	音
    ちおん	0	0	100	地温
    """)
    for raw in ["8:05nintendo", "8:05noon", "8:05notion", "8:05maenikaigi.md", "8:05goroniiku.md",
                "8:05maeniiku.com", "8:05suginiiku?foo=bar", "8:05niiku.md"] {
        #expect(engine.candidates(raw).map(\.text) == [raw])
        var session = Composition(engine: engine, live: live, autoCommit: true, eagerPreviewCandidates: idle)
        var committed = ""
        for key in raw {
            committed += session.handle(.text(String(key))) ?? ""
            if idle { session.offer(engine.candidates(session.raw), generation: session.generation) }
        }
        #expect(committed + session.marked == raw, "\(raw)")
        var entered = session
        #expect(committed + (entered.handle(.enter) ?? "") == raw, "\(raw)")
        var selecting = session
        selecting.handle(.down)
        selecting.handle(.escape)
        #expect(selecting.raw == raw && selecting.marked == raw, "\(raw)")
        #expect(committed + (session.handle(.space) ?? "") == raw + " ", "\(raw)")
    }
}

@Test func numericTimesConvertAgainAfterDeletingFileExtension() {
    var session = Composition(engine: Engine(), live: true)
    for key in "8:05goroniiku.md" { session.handle(.text(String(key))) }
    session.handle(.backspace)
    session.handle(.backspace)
    #expect(session.marked == "8:05ごろに行く。")
    session.handle(.text("m"))
    session.handle(.text("d"))
    #expect(session.handle(.enter) == "8:05goroniiku.md")
}

@Test func numericTimesStillAutoCommitLongSentences() throws {
    let engine = try previewEngine("""
    かいぎ	0	0	100	会議
    いきます	0	0	100	行きます
    """)
    let raw = "8:05goroni" + String(repeating: "kaiginiikimasu,", count: 5) + "owarimasu."
    var session = Composition(engine: engine, live: true)
    var committed = ""
    for key in raw { committed += session.handle(.text(String(key))) ?? "" }
    #expect(committed.hasPrefix("8:05ごろに"))
}

@Test func numericDatesRequireAValidISODate() {
    let engine = Engine()
    for (raw, date) in [("2026-12-30", "2026年12月30日"), ("2024-02-29", "2024年2月29日"), ("2024/2/29", "2024年2月29日")] {
        #expect(engine.candidates(raw).map(\.text) == [raw, date])
        var session = Composition(engine: engine)
        for key in raw { session.handle(.text(String(key))) }
        session.handle(.space)
        #expect(session.choices == [raw, date])
        #expect(session.handle(.text("2")) == date)
    }
    for raw in ["0000-01-01", "2025-02-29", "2024-04-31", "2024-13-01", "2024-2-29", "2024/02-29", "090-1234-5678"] {
        #expect(engine.candidates(raw).map(\.text) == [raw])
    }
}

@Test func numericChoicesKeepOriginalAndExactDigits() {
    for (raw, additions) in [
        ("0", ["〇", "０"]),
        ("-0.50", ["マイナス〇点五〇", "－０．５０"]),
        ("1234567", ["1,234,567", "百二十三万四千五百六十七", "１２３４５６７"]),
        ("-1234.50", ["-1,234.50", "マイナス千二百三十四点五〇", "－１２３４．５０"]),
        ("9007199254740993", ["9,007,199,254,740,993", "九千七兆千九百九十二億五千四百七十四万九百九十三", "９００７１９９２５４７４０９９３"]),
    ] {
        var session = Composition(engine: Engine())
        session.handle(.text(raw))
        #expect(session.candidates.map(\.text) == [raw])
        session.handle(.space)
        #expect(session.choices == [raw] + additions)
        #expect(session.raw == raw)
        #expect(session.marked == raw)
        #expect(session.handle(.text("2")) == additions[0])
        session.restore(raw)
        session.handle(.down)
        session.handle(.function(10))
        #expect(session.handle(.enter) == raw)
    }
}

@Test func numericChoicesSkipCodesAndMalformedQuantities() {
    for raw in ["00123", "-01.23", "090-1234-5678", "123-4567", "192.168.1.1", "v1.2.3", "3.14desu",
                "1,234.50", "3.", ".5", "1,2", "2024-02-31", "１２３", String(repeating: "9", count: 80)] {
        var session = Composition(engine: Engine())
        session.handle(.text(raw))
        let ordinary = session.candidates.map(\.text)
        session.handle(.space)
        #expect(session.choices == ordinary, "\(raw)")
    }
}

@Test func numericChoicesDeduplicateAndSkipSessionLearning() {
    let raw = "1234"
    let offered = ["登録語", raw, "1,234", "別候補"].map {
        Candidate(segments: [Segment(raw: raw, text: $0)], cost: 0)
    }
    var session = Composition(engine: Engine())
    session.sessionLearning = true
    for _ in 0..<2 {
        session.handle(.text(raw))
        session.offer(offered, generation: session.generation)
        session.handle(.space)
        #expect(session.choices == ["登録語", "1,234", "千二百三十四", "１２３４", raw, "別候補"])
        #expect(session.handle(.text("2")) == "1,234")
    }
}

@Test func numericInputKeepsLongVowelsAndRevisesTrailingPunctuation() {
    for live in [false, true] {
        var session = Composition(engine: Engine(), live: live)
        for (raw, expected) in [("ka-123", "かー123"), ("ko-hi-123", "こーひー123"), ("ko-hi-", "こーひー"), ("-123", "-123")] {
            for key in raw { session.handle(.text(String(key))) }
            #expect(session.marked == expected, "\(raw), live: \(live)")
            session.handle(.function(6))
            #expect(session.handle(.enter) == expected)
        }
        session.handle(.text("3"))
        session.handle(.text("."))
        #expect(session.marked == "3。")
        session.handle(.text("1"))
        #expect(session.marked == "3.1")
        session.handle(.backspace)
        #expect(session.handle(.enter) == "3。")
    }
}
