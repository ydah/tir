import Foundation
import Testing
import TirCore

@Test func correctEarlierKeysWithoutRetypingTheSuffix() {
    for live in [false, true] {
        var session = Composition(engine: Engine(), live: live)
        for key in "kzouhagithubnipushshita" { session.handle(.text(String(key))) }
        #expect(session.handle(.start) == "")
        #expect(session.marked == "kzouhagithubnipushshita")
        #expect(session.editCaret == 0)
        #expect(session.highlight == nil)
        #expect(session.choices.isEmpty)
        session.handle(.forward)
        session.handle(.forwardDelete)
        #expect(session.handle(.text("y")) == "")
        #expect(session.marked == "kyouhagithubnipushshita")
        #expect(session.editCaret == 2)
        #expect(session.handle(.space) == "")
        #expect(session.editCaret == nil)
        #expect(session.handle(.enter) == "今日はGitHubにpushした")
    }
}

@Test func keyEditingMovesByCharacterAndReportsUTF16Positions() {
    var session = Composition(engine: Engine())
    session.handle(.text("a🙂i"))
    session.handle(.backward)
    #expect(session.editCaret == 3)
    session.handle(.left)
    #expect(session.editCaret == 1)
    session.handle(.text("23"))
    #expect(session.marked == "a23🙂i")
    #expect(session.editCaret == 3)
    session.handle(.right)
    #expect(session.editCaret == 5)
    session.handle(.backspace)
    #expect(session.marked == "a23i")
    session.handle(.end)
    session.handle(.forward)
    session.handle(.forwardDelete)
    #expect(session.editCaret == 4)
    session.handle(.start)
    session.handle(.backward)
    session.handle(.backspace)
    #expect(session.editCaret == 0)
    #expect(session.marked == "a23i")
}

@Test func escapingKeyEditingKeepsCorrectionsAndResumesTyping() {
    var session = Composition(engine: Engine())
    session.handle(.text("kou"))
    session.handle(.backward)
    session.handle(.backward)
    session.handle(.text("y"))
    #expect(session.handle(.escape) == "")
    #expect(session.marked == "きょう")
    #expect(session.editCaret == nil)
    session.handle(.text("ha"))
    #expect(session.marked == "きょうは")
    session.handle(.escape)
    #expect(session.marked.isEmpty)
    session.handle(.text("a"))
    session.handle(.start)
    session.handle(.forwardDelete)
    #expect(session.raw.isEmpty)
    #expect(session.editCaret == nil)
    #expect(session.handle(.left) == nil)
}

@Test(arguments: [false, true]) func correctedEnglishUsesNormalSpaceAndTab(live: Bool) {
    var session = Composition(engine: Engine(), live: live)
    session.handle(.text("githb"))
    session.handle(.backward)
    #expect(session.handle(.text("u")) == "")
    #expect(session.handle(.space) == "GitHub ")
    #expect(session.marked.isEmpty)
    #expect(session.editCaret == nil)

    session.handle(.text("xgithubcop"))
    session.handle(.start)
    session.handle(.forwardDelete)
    #expect(session.handle(.tab) == "GitHub Copilot")
    #expect(session.marked.isEmpty)
    #expect(session.editCaret == nil)
}

@Test(arguments: [false, true]) func tabCorrectsTransposedEnglishLetters(live: Bool) {
    for (raw, expected) in [("dokcercompose", "Docker Compose"), ("tyepscript", "TypeScript"), ("tset", "test")] {
        var session = Composition(engine: Engine(), live: live)
        for key in raw { session.handle(.text(String(key))) }
        #expect(session.handle(.tab) == expected)
        #expect(session.marked.isEmpty)
    }

    var session = Composition(engine: Engine(), live: live)
    session.handle(.text("xgituhb"))
    session.handle(.start)
    session.handle(.forwardDelete)
    #expect(session.handle(.tab) == "GitHub")
    #expect(session.editCaret == nil)
    #expect(session.marked.isEmpty)
}

@Test(arguments: [false, true]) func tabLeavesRegisteredAndUnmatchedInputAlone(live: Bool) throws {
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    try "gituhb\t社内用語\nまに\t真庭\n".write(to: file, atomically: true, encoding: .utf8)
    let engine = try Engine(dictionary: nil, userDictionary: file)
    for raw in ["gituhb", "mani", "issue", "gti", "tyepScript", "git_uhb", "https://gituhb", "きょう"] {
        var session = Composition(engine: engine, live: live)
        session.handle(.text(raw))
        let marked = session.marked
        #expect(session.handle(.tab) == nil)
        #expect(session.marked == marked)
        session.handle(.escape)
        #expect(session.marked.isEmpty)
    }
}

@Test(arguments: [false, true]) func unmatchedTabKeepsTheEditedTextAndCaret(live: Bool) {
    var session = Composition(engine: Engine(), live: live)
    session.handle(.text("kyxou"))
    session.handle(.start)
    session.handle(.forward)
    session.handle(.forward)
    session.handle(.forwardDelete)
    #expect(session.handle(.tab) == nil)
    #expect(session.marked == "kyou")
    #expect(session.editCaret == 2)
    #expect(session.handle(.enter) == (live ? "今日" : "きょう"))
}

@Test(arguments: [false, true]) func correctedEnglishKeepsTrailingPunctuation(live: Bool) {
    for (raw, punctuation, expected) in [("githubcopilot", ".", "GitHub Copilot."),
                                        ("github", ",", "GitHub,"),
                                        ("github", "...", "GitHub..."),
                                        ("kyou", ".", live ? "今日。" : "きょう。")] {
        var session = Composition(engine: Engine(), live: live)
        session.handle(.text(raw + "x"))
        session.handle(.backward)
        session.handle(.forwardDelete)
        for key in punctuation { #expect(session.handle(.text(String(key))) == "") }
        #expect(session.marked == raw + punctuation)

        var resumed = session
        #expect(resumed.handle(.escape) == "")
        #expect(resumed.marked == expected)
        #expect(resumed.editCaret == nil)
        #expect(resumed.handle(.enter) == expected)

        var literal = session
        literal.handle(.function(10))
        #expect(literal.marked == raw + punctuation)
        #expect(literal.handle(.escape) == "")
        #expect(literal.marked == expected)
        #expect(literal.handle(.enter) == expected)

        #expect(session.handle(.enter) == expected)
    }
}

@Test(arguments: [false, true], [false, true])
func cancellingConversionKeepsTypingPunctuation(live: Bool, eager: Bool) {
    let engine = Engine()
    for (raw, expected) in [("hello,", "Hello,"), ("first.", "first."), ("git.", "git."),
                            ("abc.", "abc."), ("github...", "GitHub..."),
                            ("kyou.", live ? "今日。" : "きょう。"),
                            ("kyouhagithub.", live ? "今日はGitHub." : "きょうはGitHub.")] {
        var session = Composition(engine: engine, live: live, autoCommit: true, eagerPreviewCandidates: eager)
        for key in raw { session.handle(.text(String(key))) }
        #expect(session.marked == expected)

        var transitions: [(Key?, Key)] = [(.function(10), .escape), (.up, .escape), (.left, .escape),
                                          (nil, .escape), (nil, .backspace)]
        if raw.hasPrefix("kyou") { transitions.append((.space, .escape)) }
        for (open, cancel) in transitions {
            var preview = session
            if let open {
                #expect(preview.handle(open) == "")
                if open == .space { #expect(preview.handle(.up) == "") }
            } else {
                preview.suggest(["translation"], generation: preview.generation)
            }
            #expect(!preview.choices.isEmpty)
            #expect(preview.handle(cancel) == "")
            #expect(preview.choices.isEmpty)
            #expect(preview.marked == expected, "\(raw), \(open), \(cancel)")
            #expect(preview.handle(.enter) == expected)
        }
    }
}

@Test(arguments: [false, true], [false, true])
func cancellingConversionKeepsPendingReranking(live: Bool, eager: Bool) {
    var session = Composition(engine: Engine(), live: live, autoCommit: true, eagerPreviewCandidates: eager)
    session.handle(.text("kyou"))
    let offered = Candidate(segments: [Segment(raw: "kyou", text: "予定")], cost: 0)
    session.offer([offered], generation: session.generation)

    for open in [Key.space, .function(10)] {
        var preview = session
        preview.handle(open)
        #expect(preview.handle(.escape) == "")
        #expect(preview.marked == (live ? "予定" : "きょう"))
        #expect(preview.handle(.space) == "")
        #expect(preview.handle(.enter) == "予定")
    }

    session.suggest(["translation"], generation: session.generation)
    var protected = session
    _ = protected.discardPersonalization()
    protected.handle(.escape)
    #expect(protected.handle(.space) == "")
    #expect(protected.handle(.enter) == "今日")

    #expect(session.handle(.backspace) == "")
    #expect(session.marked == (live ? "予定" : "きょう"))
    #expect(session.handle(.space) == "")
    #expect(session.handle(.enter) == "予定")
}

@Test(arguments: [false, true], [
    ("z/", "・"), ("z.", "…"), ("z,", "‥"), ("zh", "←"), ("zj", "↓"),
    ("zk", "↑"), ("zl", "→"), ("z-", "〜"), ("z[", "『"), ("z]", "』"),
])
func symbolShortcutsUseNormalConversion(live: Bool, example: (keys: String, symbol: String)) {
    let (keys, symbol) = example
    let engine = Engine()
    var session = Composition(engine: engine, live: live)
    for key in keys { #expect(session.handle(.text(String(key))) == "") }
    #expect(session.marked == symbol)
    var confirmed = session
    #expect(confirmed.handle(.enter) == symbol)
    var literal = session
    literal.handle(.function(10))
    #expect(literal.handle(.enter) == keys)
    #expect(session.handle(.space) == "")
    #expect(session.marked == symbol)
    #expect(session.choices.contains(keys))

    var edited = Composition(engine: engine, live: live)
    edited.handle(.text("x" + keys))
    edited.handle(.start)
    edited.handle(.forwardDelete)
    #expect(edited.handle(.enter) == symbol)
}

@Test(arguments: [false, true]) func symbolShortcutsPreserveLiteralInput(live: Bool) {
    let engine = Engine()
    for keys in ["Z.", "Z,", "Z/", "z/dir/", "z/.git", "z/README.md", "https://example.com/z/"] {
        var session = Composition(engine: engine, live: live)
        for key in keys { session.handle(.text(String(key))) }
        var offered = session
        offered.offer(engine.candidates(keys), generation: session.generation)
        #expect(offered.handle(.enter) == keys)
        #expect(session.handle(.enter) == keys)
    }
}

@Test(arguments: [false, true], [false, true])
func symbolPunctuationAfterJapanese(live: Bool, eager: Bool) throws {
    let engine = try previewEngine("""
    きょう	0	0	100	今日
    は	0	0	100	は
    にほんご	0	0	100	日本語
    ほん	0	0	100	本
    を	0	0	100	を
    えき	0	0	100	駅
    で	0	0	100	で
    はい	0	0	100	はい
    いいえ	0	0	100	いいえ
    まあ	0	0	100	まあ
    か	0	0	100	か
    ありがとう	0	0	100	ありがとう
    こんにちは	0	0	100	こんにちは
    """)
    for (keys, expected) in [("kyouz.", live ? "今日…" : "きょう…"),
                             ("kyouhaz.", live ? "今日は…" : "きょうは…"),
                             ("nihongoz,", live ? "日本語‥" : "にほんご‥"),
                             ("arigatouz.", "ありがとう…"),
                             ("konnichihaz,", "こんにちは‥"),
                             ("honwoz.", live ? "本を…" : "ほんを…"),
                             ("kyouhaekidez,", live ? "今日は駅で‥" : "きょうはえきで‥"),
                             ("haiz.", "はい…"),
                             ("iiez,", "いいえ‥"),
                             ("maaz,", "まあ‥"),
                             ("kaz.", "かz.")] {
        var session = Composition(engine: engine, live: live, autoCommit: true, eagerPreviewCandidates: eager)
        for key in keys { session.handle(.text(String(key))) }
        #expect(session.marked == expected)
        var literal = session
        literal.handle(.function(10))
        #expect(literal.handle(.enter) == keys)
        #expect(session.handle(.enter) == expected)

        session.handle(.text("x" + keys))
        session.handle(.start)
        session.handle(.forwardDelete)
        #expect(session.handle(.enter) == expected)
    }
}

@Test func committedEditsUseTheNormalReadingOrFunctionKey() {
    for live in [true, false] {
        for key in [Key.enter, .direct, .japanese] {
            var session = Composition(engine: Engine(), live: live)
            session.handle(.text("you"))
            session.handle(.start)
            session.handle(.text("k"))
            #expect(session.handle(key) == (live ? "今日" : "きょう"))
            #expect(session.isDirect == (key == .direct))
            #expect(session.editCaret == nil)
        }
    }
    for (n, expected) in [(6, "かん"), (7, "カン"), (8, "ｶﾝ"), (9, "ｋａｎ"), (10, "kan")] {
        var session = Composition(engine: Engine())
        session.handle(.text("kn"))
        session.handle(.backward)
        session.handle(.text("a"))
        session.handle(.function(n))
        #expect(session.editCaret == nil)
        #expect(session.handle(.enter) == expected)
    }
}

@Test func keyEditingIgnoresPendingAndIncomingCandidates() {
    var session = Composition(engine: Engine())
    session.handle(.text("kyou"))
    let old = session.generation
    let other = Candidate(segments: [Segment(raw: "kyou", text: "京")], cost: 0)
    session.offer([other], generation: old)
    session.handle(.backward)
    session.suggest(["today"], generation: old)
    session.offer([other], generation: session.generation)
    session.suggest(["today"], generation: session.generation)
    #expect(session.marked == "kyou")
    #expect(session.editCaret == 3)
    session.handle(.space)
    #expect(session.marked == "今日")
}

@Test func keyEditingDoesNotCommitLivePrefixes() {
    var session = Composition(engine: Engine(), live: true)
    let prefix = String(repeating: "x", count: 61)
    session.handle(.text(prefix + "ab"))
    let parts = [Segment(raw: prefix, text: "安定"), Segment(raw: "a", text: "あ"), Segment(raw: "b", text: "b")]
    session.offer([Candidate(segments: parts, cost: 0)], generation: session.generation)
    #expect(session.marked == "安定あb")
    session.handle(.start)
    #expect(session.handle(.text("k")) == "")
    #expect(session.handle(.escape) == "")
    #expect(session.raw == "k" + prefix + "ab")
    #expect(!session.marked.contains("安定"))
}

@Test func keyEditingShortcutsPassThroughOutsidePreedit() {
    var session = Composition(engine: Engine())
    let shortcuts: [Key] = [.backward, .forward, .start, .end, .forwardDelete]
    for key in shortcuts { #expect(session.handle(key) == nil) }
    session.handle(.direct)
    for key in shortcuts { #expect(session.handle(key) == nil) }
    session.handle(.japanese)
    session.handle(.text("kyouha"))
    for key in [Key.forward, .end, .forwardDelete] { #expect(session.handle(key) == nil) }
    session.handle(.right)
    #expect(session.highlight != nil)
    for key in shortcuts { #expect(session.handle(key) == nil) }
    #expect(session.handle(.enter) == "今日は")
}
