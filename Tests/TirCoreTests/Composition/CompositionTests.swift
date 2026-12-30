import Foundation
import Testing
import TirCore

@Test func keySequences() {
    let examples: [([Key], String, String)] = [
        ([.text("kyou"), .backspace], "きょ", ""),
        ([.text("kyou"), .space], "今日", ""),
        ([.text("kyou"), .space, .escape], "きょう", ""),
        ([.text("kyou"), .space, .enter], "", "今日"),
        ([.text("kyou"), .space, .text("a")], "あ", "今日"),
        ([.text("kyou"), .space, .text("1")], "", "今日"),
        ([.text("kan"), .enter], "", "かん"),
        ([.text("ka"), .escape], "", ""),
        ([.text("ka"), .function(6)], "か", ""),
        ([.text("ka"), .function(7)], "カ", ""),
        ([.text("ka"), .function(8)], "ｶ", ""),
        ([.text("ka"), .function(9)], "ｋａ", ""),
        ([.text("ka"), .function(10)], "ka", ""),
        ([.text("ka"), .function(10), .space], "", "ka "),
        ([.text("kyouh")], "きょうh", ""),
        ([.text("github"), .space], "", "GitHub "),
        ([.text("12github"), .space], "", "12GitHub "),
        ([.text("gith"), .tab], "", "GitHub"),
        ([.text("kyou"), .text(".")], "きょう。", ""),
        ([.text("github"), .text(",")], "GitHub,", ""),
    ]
    for (keys, display, committed) in examples {
        var session = Composition(engine: Engine())
        let output = keys.compactMap { session.handle($0) }.joined()
        #expect(session.marked == display, "\(keys)")
        #expect(output == committed, "\(keys)")
    }
}

@Test func typingAfterAChoiceCommitsItBeforeStartingNewInput() {
    var typing = Composition(engine: Engine())
    typing.handle(.text("kyou"))
    let nextKey = Key.text("a")
    #expect(!typing.commitsBeforeTyping(nextKey))

    var editing = typing
    editing.handle(.backward)
    #expect(!editing.commitsBeforeTyping(nextKey))
    #expect(editing.handle(nextKey) == "")
    #expect(editing.raw == "kyoau")

    typing.handle(.space)
    typing.suggest(["Today", "This day"], generation: typing.generation)
    typing.handle(.down)
    #expect(typing.commitsBeforeTyping(nextKey))
    #expect(!typing.commitsBeforeTyping(.text("1")))
    #expect(!typing.commitsBeforeTyping(.enter))

    var numbered = typing
    #expect(numbered.handle(.text("1")) == "Today")
    #expect(numbered.raw.isEmpty)

    var entered = typing
    #expect(entered.handle(.enter) == "This day")
    #expect(entered.handle(nextKey) == "")
    #expect(typing.handle(nextKey) == "This day")
    #expect(typing.raw == entered.raw)
    #expect(typing.marked == entered.marked)
}

@Test func directPassesThroughKeysAndJapaneseResumesInput() {
    var session = Composition(engine: Engine())
    #expect(session.handle(.enter) == nil)
    #expect(session.handle(.text("a")) == "")
    #expect(session.handle(.direct) == "あ")
    #expect(session.handle(.text("i")) == nil)
    #expect(session.handle(.japanese) == "")
    #expect(session.handle(.text("i")) == "")
    #expect(session.marked == "い")
}

@Test func finalizedTextCompletesReadingWithoutChangingPreedit() {
    var session = Composition(engine: Engine())
    let raw = "moushiwakearimasen"
    session.handle(.text(raw))
    let generation = session.generation

    #expect(session.finalizedText == "もうしわけありません")
    #expect(session.raw == raw)
    #expect(session.generation == generation)
    #expect(session.marked == "もうしわけありませn")
    #expect(session.handle(.enter) == "もうしわけありません")
}

@Test func segmentSelectionAndResizePreserveOriginalKeys() {
    var session = Composition(engine: Engine())
    session.restore("kyouha")
    #expect(session.marked == "今日は")
    session.handle(.right)
    #expect(session.highlight == NSRange(location: 2, length: 1))
    session.handle(.function(7))
    #expect(session.marked == "今日ハ")
    session.handle(.left)
    session.handle(.expand)
    #expect(session.highlight == NSRange(location: 0, length: session.marked.utf16.count))
    session.handle(.shrink)
    #expect(session.highlight == NSRange(location: 0, length: 2))
    #expect(session.raw == "kyouha")
}

@Test func staleAndUnsolicitedResultsCannotReplaceUserSelection() {
    var session = Composition(engine: Engine(), live: true)
    session.handle(.text("kyou"))
    let generation = session.generation
    #expect(session.marked == "今日")
    session.suggest(["today", "this day"], generation: generation)
    session.handle(.down)
    session.offer([Candidate(segments: [Segment(raw: "kyou", text: "京")], cost: 0)], generation: session.generation)
    #expect(session.marked == "this day")
    #expect(session.handle(.enter) == "this day")
    session.handle(.text("a"))
    session.suggest(["today"], generation: generation)
    #expect(session.choices.isEmpty)
    #expect(session.marked != "today")
}

@Test(arguments: [false, true], [Key.escape, .backspace])
func cancellingSuggestionsRestoresTheSelectedConversionPage(live: Bool, cancel: Key) {
    var session = Composition(engine: Engine(), live: live)
    let raw = "hashi"
    session.handle(.text(raw))
    let choices = (1...12).map { "候補\($0)" }
    let candidates = choices.map { Candidate(segments: [Segment(raw: raw, text: $0)], cost: 0) }
    session.offer(candidates, generation: session.generation)
    session.handle(.space)
    session.handle(.pageDown)
    session.handle(.down)
    #expect(session.marked == "候補11")

    let generation = session.generation
    session.suggest(["Chopsticks"], generation: generation)
    session.suggest(["A pair of chopsticks"], generation: generation)
    #expect(session.marked == "A pair of chopsticks")
    #expect(session.hasChoicesBeforeSuggestion)
    #expect(session.handle(cancel) == "")
    #expect(!session.hasChoicesBeforeSuggestion)
    session.suggest(["Old response"], generation: generation)
    #expect(session.choices == choices)
    #expect(session.marked == "候補11")

    var page = session
    #expect(page.handle(.text("1")) == "候補10")
    #expect(session.handle(.enter) == "候補11")
}

@Test func cancellingSuggestionsRestoresScriptConversion() {
    for (n, expected) in [(6, "かん"), (7, "カン"), (8, "ｶﾝ"), (9, "ｋａｎ"), (10, "kan")] {
        var session = Composition(engine: Engine())
        session.handle(.text("kan"))
        session.handle(.function(n))
        session.suggest(["can"], generation: session.generation)
        #expect(session.handle(.escape) == "")
        #expect(session.choices == [expected])
        #expect(session.handle(.enter) == expected)
    }
}

@Test func cancellingSuggestionsRestoresTheEditedSegment() {
    var session = Composition(engine: Engine())
    session.restore("kyouha")
    session.handle(.right)
    session.handle(.function(7))
    session.suggest(["Today"], generation: session.generation)
    #expect(session.handle(.backspace) == "")
    #expect(session.choices == ["ハ"])
    #expect(session.highlight == NSRange(location: 2, length: 1))
    #expect(session.handle(.enter) == "今日ハ")
}

@Test(arguments: [false, true])
func cancellingSuggestionsDuringTypingKeepsTyping(live: Bool) {
    var session = Composition(engine: Engine(), live: live)
    session.handle(.text("kyou"))
    session.suggest(["Today"], generation: session.generation)
    #expect(session.handle(.escape) == "")
    #expect(session.choices.isEmpty)
    #expect(session.handle(.enter) == (live ? "今日" : "きょう"))
}

@Test func suggestionCancellationDoesNotRestoreDiscardedCandidates() {
    var session = Composition(engine: Engine(), live: true)
    session.handle(.text("hashi"))
    let candidates = ["橋", "個人用の候補"].map {
        Candidate(segments: [Segment(raw: "hashi", text: $0)], cost: 0)
    }
    session.offer(candidates, generation: session.generation)
    session.handle(.space)
    session.handle(.down)
    let generation = session.generation
    session.suggest(["Bridge"], generation: generation)

    var typing = session
    #expect(typing.handle(.text("a")) == "Bridge")
    typing.suggest(["Old response"], generation: generation)
    #expect(typing.handle(.escape) == "")
    #expect(typing.raw.isEmpty)

    var userChoice = session
    userChoice.handle(.function(7))
    #expect(userChoice.handle(.escape) == "")
    #expect(userChoice.choices.isEmpty)
    #expect(userChoice.handle(.enter) == "橋")

    var segmentEdit = session
    segmentEdit.handle(.left)
    #expect(segmentEdit.handle(.escape) == "")
    #expect(segmentEdit.choices.isEmpty)
    #expect(segmentEdit.handle(.enter) == "橋")

    _ = session.discardPersonalization()
    session.suggest(["Old response"], generation: generation)
    #expect(session.handle(.escape) == "")
    #expect(session.choices.isEmpty)
    #expect(session.handle(.enter) == "橋")
}

@Test func cancellingSuggestionsAfterRestoreWithoutUndoReturnsToTyping() {
    var session = Composition(engine: Engine())
    session.restore("hello", undo: false)
    session.suggest(["Hello"], generation: session.generation)
    #expect(session.marked == "Hello")
    var backspace = session
    #expect(backspace.handle(.backspace) == "")
    #expect(backspace.raw == "hello")
    #expect(backspace.choices.isEmpty)
    session.cancelRestore()
    #expect(session.raw.isEmpty)
    #expect(session.choices.isEmpty)
}

@Test(arguments: [false, true], [Key.escape, .backspace])
func proofreadingUsesLiteralText(live: Bool, cancel: Key) {
    var session = Composition(engine: Engine(), live: live)
    let original = "I saw teh report. "
    let corrected = "I saw the report. "
    let opened = session.proofread(original, suggestions: [corrected, original])
    #expect(opened)
    let generation = session.generation

    session.offer([Candidate(segments: [Segment(raw: original, text: "い")], cost: 0)],
                  generation: generation)
    #expect(session.marked == corrected)
    #expect(session.choices == [corrected, original])

    session.handle(.left)
    session.handle(.function(7))
    #expect(session.choices == [corrected, original])

    var originalChoice = session
    #expect(originalChoice.handle(.text("2")) == original)
    var correctedChoice = session
    #expect(correctedChoice.handle(.enter) == corrected)

    #expect(session.handle(cancel) == original)
    session.suggest([corrected], generation: generation)
    #expect(session.raw.isEmpty)
    #expect(session.choices.isEmpty)
}

@Test func proofreadingPassesTabThrough() {
    var session = Composition(engine: Engine())
    let opened = session.proofread("gith", suggestions: ["git", "gith"])
    #expect(opened)
    #expect(session.handle(.tab) == nil)
    #expect(session.marked == "git")
    #expect(session.handle(.escape) == "gith")
}

@Test(arguments: [false, true], [Key.direct, .japanese])
func switchingInputModeRestoresProofreadingOriginal(live: Bool, mode: Key) throws {
    var session = Composition(engine: Engine(), live: live)
    let original = "I saw teh report. "
    let corrected = "I saw the report. "
    let opened = session.proofread(original, suggestions: [corrected, original])
    try #require(opened)
    #expect(session.marked == corrected)
    #expect(session.handle(mode) == original)
    #expect(session.marked.isEmpty)
    #expect(session.choices.isEmpty)
    #expect(session.isDirect == (mode == .direct))
}

@Test func delayedResultsWaitForSpaceAndPreferencesAffectTheirOrder() {
    var session = Composition(engine: Engine())
    session.handle(.text("hashi"))
    let results = ["箸", "はし"].map { Candidate(segments: [Segment(raw: "hashi", text: $0)], cost: 0) }
    session.preferences = ["hashi": ["はし": 100]]
    session.offer(results, generation: session.generation)
    #expect(session.choices.isEmpty)
    session.handle(.space)
    #expect(session.choices == ["はし", "箸"])
    session.handle(.space)
    #expect(session.handle(.enter) == "箸")
}

@Test func previewWaitsForSpaceEvenWhenModelChoosesLatinText() {
    var session = Composition(engine: Engine())
    session.handle(.text("kyou"))
    session.offer([Candidate(segments: [Segment(raw: "kyou", text: "Kyou")], cost: 0)], generation: session.generation)
    #expect(session.marked == "きょう")
    #expect(session.handle(.space) == "")
    #expect(session.marked == "Kyou")
}

@Test func liveConversionProtectsStablePrefix() {
    var session = Composition(engine: Engine(), live: true)
    session.handle(.text("abc"))
    let first = [Segment(raw: "a", text: "亜"), Segment(raw: "b", text: "美"), Segment(raw: "c", text: "氏")]
    session.offer([Candidate(segments: first, cost: 0)], generation: session.generation)
    let changed = [Segment(raw: "a", text: "阿")] + first.dropFirst()
    session.offer([Candidate(segments: changed, cost: 0)], generation: session.generation)
    #expect(session.marked == "亜美氏")
    session.handle(.text("d"))
    #expect(session.marked.hasPrefix("亜"))
    session.handle(.text("e"))
    #expect(session.marked.hasPrefix("亜"))
}

@Test func onlyClearWholeSearchEvidenceCanRestoreAStableReading() {
    var session = Composition(engine: Engine(), live: true)
    session.handle(.text("hashihashihashi"))
    let bridge = Segment(raw: "hashi", text: "橋")
    let kana = Segment(raw: "hashi", text: "はし")
    let original = Candidate(segments: [bridge, bridge, bridge], cost: 50_000)
    let revised = Candidate(segments: [kana, bridge, bridge], cost: 48_400)
    #expect(session.marked == "橋橋橋")

    for offers in [
        [revised],
        [revised, original, Candidate(segments: original.segments, cost: 48_401)],
        [Candidate(segments: revised.segments, cost: 48_401), original],
        [Candidate(segments: [Segment(raw: "hashi", text: "箸"), bridge, bridge], cost: 0), original],
        [Candidate(segments: [kana, kana, bridge], cost: 0), original],
        [Candidate(segments: [kana, Segment(raw: "hashihashi", text: "橋橋")], cost: 0), original],
    ] {
        var unchanged = session
        unchanged.offer(offers, generation: unchanged.generation)
        #expect(unchanged.marked == "橋橋橋")
    }
    session.offer([revised, original], generation: session.generation, rerankingPreview: true)
    #expect(session.marked == "橋橋橋")
    session.offer([revised, original], generation: session.generation)
    #expect(session.marked == "はし橋橋")
    session.handle(.text("a"))
    #expect(session.marked == "はし橋橋あ")
}

@Test(arguments: [false, true])
func liveCandidatesReflectClippedPreviewsAndLaterReplacements(eager: Bool) {
    let engine = Engine()
    var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: eager)
    session.handle(.text("nihash"))
    let prefix = Segment(raw: "ni", text: "二")
    let initial = [prefix, Segment(raw: "ha", text: "葉"), Segment(raw: "sh", text: "市")]
    session.offer([Candidate(segments: initial, cost: 0)], generation: session.generation)
    session.handle(.text("i"))
    let choices = engine.candidates("hashi").map { Candidate(segments: [prefix] + $0.segments, cost: $0.cost) }
    #expect(choices.count > 1)
    #expect(session.candidates == choices)
    #expect(session.choices.isEmpty)

    let wrongPrefix = Candidate(segments: [Segment(raw: "nihashi", text: "別の候補")], cost: 9)
    session.offer([wrongPrefix], generation: session.generation, rerankingPreview: true)
    #expect(session.candidates == choices)
    let reranked = Array(choices.reversed())
    session.offer(reranked, generation: session.generation, rerankingPreview: true)
    #expect(session.candidates == reranked)
    #expect(session.marked == reranked.first?.text)

    var offered = session
    offered.offer([wrongPrefix], generation: offered.generation)
    #expect(offered.candidates == reranked)
    #expect(offered.handle(.space) == "")
    #expect(offered.candidates == [wrongPrefix])

    session.handle(.backward)
    #expect(session.candidates.isEmpty)
    session.handle(.space)
    #expect(session.candidates == engine.candidates("nihashi"))
}

@Test func automaticCommitLeavesTheLastTwoSegmentsEditable() {
    let prefix = String(repeating: "x", count: 61)
    for enabled in [true, false] {
        var session = Composition(engine: Engine(), live: true, autoCommit: enabled)
        session.handle(.text(prefix + "ab"))
        let parts = [Segment(raw: prefix, text: "安定"), Segment(raw: "a", text: "あ"), Segment(raw: "b", text: "b")]
        session.offer([Candidate(segments: parts, cost: 0)], generation: session.generation)
        #expect(!session.commitsBeforeTyping(.text("c")))
        #expect(session.handle(.text("c")) == (enabled ? "安定" : ""))
        #expect(session.raw == (enabled ? "abc" : prefix + "abc"))
    }
}

@Test(arguments: [false, true]) func automaticCommitKeepsTheSuffixContext(eager: Bool) throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")
    try """
    ほん\t0\t0\t300\t本
    かぜ\t0\t0\t300\t風邪
    しゃしん\t0\t0\t300\t写真
    を\t0\t0\t300\tを
    とっ\t0\t0\t300\t取っ
    とっ\t0\t0\t500\t撮っ
    た\t0\t0\t300\tた
    """.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "1\n0\n".write(to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)
    var session = Composition(engine: engine, live: true, autoCommit: true, eagerPreviewCandidates: eager)

    let input = String(repeating: "hon.", count: 11) + "kaze.shashinwototta"
    let prefix = String(repeating: "本。", count: 11) + "風邪。写真を"
    for key in input { #expect(session.handle(.text(String(key))) == "") }
    #expect(session.marked == prefix + "撮った")
    #expect(session.handle(.text(".")) == prefix)
    #expect(session.context.isEmpty)
    #expect(session.marked == "撮った。")
    #expect(session.handle(.space) == "")
    #expect(session.handle(.enter) == "撮った。")
}

@Test func pageNumbersSelectVisibleCandidate() {
    var session = Composition(engine: Engine())
    session.handle(.text("ka"))
    session.suggest((1...12).map { "候補\($0)" }, generation: session.generation)
    session.handle(.up)
    #expect(session.handle(.text("1")) == "候補10")
}

@Test func pageKeysWrapAndSelectFromPartialPages() {
    var session = Composition(engine: Engine())
    #expect(session.handle(.pageUp) == nil)
    session.handle(.text("ka"))
    #expect(session.handle(.pageDown) == nil)
    session.suggest((1...21).map { "候補\($0)" }, generation: session.generation)
    session.handle(.down)
    #expect(session.handle(.pageDown) == "")
    #expect(session.marked == "候補10")
    session.handle(.pageUp)
    #expect(session.marked == "候補1")
    session.handle(.pageUp)
    #expect(session.marked == "候補19")
    session.handle(.pageDown)
    #expect(session.marked == "候補1")
    session.handle(.pageUp)
    #expect(session.handle(.text("4")) == "")
    #expect(session.handle(.text("3")) == "候補21")
}

@Test func mixedSentenceConvertsFromIndividualKeystrokes() {
    for live in [false, true] {
        var session = Composition(engine: Engine(), live: live)
        for c in "kyouhagithubnipushshita" { session.handle(.text(String(c))) }
        #expect(session.handle(.space) == "")
        #expect(session.handle(.enter) == "今日はGitHubにpushした")
    }
}

@Test func spaceOpensCandidatesWhenMixedInputEndsInEnglish() {
    let examples = [
        ("gitdecommit", "gitでcommit"),
        ("xcodedebuild", "Xcodeでbuild"),
        ("kyouqzx", "今日qzx"),
    ]
    for live in [false, true] {
        for (keys, expected) in examples {
            var session = Composition(engine: Engine(), live: live)
            for key in keys { session.handle(.text(String(key))) }
            #expect(session.handle(.space) == "", "\(keys), live: \(live)")
            #expect(session.handle(.enter) == expected, "\(keys), live: \(live)")
        }
    }
}

@Test func spaceSearchOnlyExtendsHiddenPages() {
    var session = Composition(engine: Engine())
    session.handle(.text("ka"))
    session.suggest((1...9).map { "候補\($0)" }, generation: session.generation)
    let extra = Candidate(segments: [Segment(raw: "ka", text: "花")], cost: 0)
    session.extend([extra, extra], generation: session.generation)
    #expect(session.marked == "候補1")
    #expect(session.choices.count == 10)
    session.handle(.up)
    #expect(session.marked == "花")
}
