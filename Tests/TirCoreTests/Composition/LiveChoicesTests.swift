import Foundation
import Testing
import TirCore

@Test(arguments: [64, 65])
func longLiveChoicesMatchFullSearch(length: Int) {
    let engine = Engine()
    let suffix = "hashi"
    let input = String(repeating: "あ", count: length - suffix.count) + suffix
    let expected = engine.candidates(input)
    var session = Composition(engine: engine, live: true, autoCommit: false)
    session.handle(.text(input))
    #expect(session.marked == expected.first?.text)
    #expect(session.candidates == expected)
    #expect(session.handle(.space) == "")
    #expect(session.choices.count > 1)
    #expect(session.choices == expected.map(\.text))
}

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

@Test(arguments: [false, true], [false, true])
func rerankingKeepsOrdinaryLiveChoices(reordered: Bool, eager: Bool) {
    var normal = Composition(engine: Engine(), live: true, autoCommit: true, eagerPreviewCandidates: eager)
    normal.context = "この前は"
    for character in "hashihashihashi" { normal.handle(.text(String(character))) }

    var reranked = normal
    let paths = normal.candidates
    let bonuses = ["箸橋橋": 1000, "橋橋箸": 800]
    let offers = if reordered {
        paths.map { Candidate(segments: $0.segments, cost: $0.cost - bonuses[$0.text, default: 0]) }
            .sorted { $0.cost < $1.cost }
    } else {
        paths
    }
    if reordered { #expect(offers.first?.text == "箸橋橋") }
    reranked.offer(offers, generation: reranked.generation, rerankingPreview: true)

    let marked = reordered ? "橋橋箸" : "橋橋橋"
    #expect(reranked.marked == marked)
    #expect(normal.handle(.space) == "")
    #expect(normal.choices.contains("箸橋橋"))
    #expect(reranked.handle(.space) == "")
    #expect(reranked.choices.first == marked)
    #expect(reranked.choices.sorted() == normal.choices.sorted())
}

@Test(arguments: [Key.space, .up, .down], [
    ("amegayamimashita", "あめがやみました", "雨がやみました"),
    ("はしをかける", "はしをかける", "橋をかける"),
    ("ohiruhananinishiyou", "おひるはなににしよう", "お昼はなににしよう"),
    ("わたしをいたわってくれた", "わたしをいたわってくれた", "私をいたわってくれた"),
])
func openingLiveChoicesPrefersKnownJapaneseWordsOverUnregisteredKana(
    key: Key, example: (input: String, reading: String, converted: String)
) {
    let engine = Engine()
    for idleSearch in [false, true] {
        var session = Composition(engine: engine, live: true)
        for character in example.input { session.handle(.text(String(character))) }
        if idleSearch { session.offer(engine.candidates(session.raw), generation: session.generation) }

        #expect(session.handle(key) == "")
        #expect(session.choices.first == example.converted)
        #expect(session.choices.contains(example.reading))
        #expect(session.handle(.enter) == example.converted)
    }
}

@Test(arguments: [
    ("ウカガエル", "うかがえる"),
    ("かぶしきがいしゃにかいしょうする", "かぶしきがいしゃにかいしょうする"),
    ("nekogahizanouedeneteiru", "ねこがひざのうえでねている"),
])
func openingLiveChoicesKeepsAnUnsupportedReading(example: (input: String, reading: String)) {
    var session = Composition(engine: Engine(), live: true)
    for character in example.input { session.handle(.text(String(character))) }
    #expect(session.handle(.space) == "")
    #expect(session.choices.first == example.reading)
}

@Test(arguments: ["あめがやみました", "amegayamimashita"])
func openingLiveChoicesKeepsRegisteredKana(registration: String) throws {
    let kana = "あめがやみました"
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    try "\(registration)\t\(kana)\n".write(to: file, atomically: true, encoding: .utf8)
    let engine = try Engine(dictionary: nil, userDictionary: file)
    var session = Composition(engine: engine, live: true)
    for character in "amegayamimashita" { session.handle(.text(String(character))) }
    #expect(session.handle(.space) == "")
    #expect(session.choices.first == kana)
}

@Test func openingLiveChoicesKeepsLearnedKana() throws {
    let input = "amegayamimashita", kana = "あめがやみました"
    var session = Composition(engine: Engine(), live: true)
    session.sessionLearning = true
    for character in input { session.handle(.text(String(character))) }
    session.handle(.space)
    let index = try #require(session.choices.firstIndex(of: kana))
    #expect(session.handle(.text(String(index + 1))) == kana)
    for character in input { session.handle(.text(String(character))) }
    #expect(session.marked == kana)
    var direct = session
    #expect(direct.handle(.enter) == kana)
    session.handle(.space)
    #expect(session.choices.first == kana)

    session.reset()
    session.sessionLearning = false
    session.preferences = [input: [kana: 1]]
    for character in input { session.handle(.text(String(character))) }
    session.handle(.space)
    #expect(session.choices.first == kana)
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

@Test(arguments: [false, true])
func openingLiveChoicesUsesFullOffersWhileThePreviewKeepsItsPrefix(confirmsPreview: Bool) {
    var session = Composition(engine: Engine(), live: true)
    session.handle(.text("abc"))
    let preview = Candidate(segments: [
        Segment(raw: "a", text: "亜"), Segment(raw: "b", text: "美"), Segment(raw: "c", text: "氏"),
    ], cost: 0)
    session.offer([preview], generation: session.generation)
    let full = Candidate(segments: [Segment(raw: "abc", text: confirmsPreview ? "亜美氏" : "阿部氏")], cost: 0)
    let alternate = Candidate(segments: [
        Segment(raw: "a", text: "亜"), Segment(raw: "b", text: "美"), Segment(raw: "c", text: "市"),
    ], cost: 1)
    let offers = [full, confirmsPreview ? alternate : preview]
    session.offer(offers, generation: session.generation)
    #expect(session.marked == "亜美氏")
    var direct = session
    #expect(direct.handle(.enter) == "亜美氏")
    #expect(session.handle(.space) == "")
    #expect(session.choices == offers.map(\.text))
}

private let mixedCaseInputs = [
    ("kyouhaekidekaigiwoshitafooBar", "今日は駅で会議をshitafooBar"),
    ("kyouhaekidemachiawasewoshitafooBar", "今日は駅でmachiawasewoshitafooBar"),
]

@Test(arguments: [Key.space, .up, .down], [false, true])
func openingLiveChoicesKeepsJapaneseBeforeMixedCaseInput(key: Key, offered: Bool) {
    for (keys, preview) in mixedCaseInputs {
        var session = Composition(engine: Engine(), live: true)
        for character in keys { session.handle(.text(String(character))) }

        if offered {
            let raw = Candidate(segments: [Segment(raw: keys, text: keys)], cost: 0)
            session.offer([raw], generation: session.generation)
        }
        #expect(session.marked == preview)
        #expect(session.handle(key) == "")
        #expect(session.raw == keys)
        #expect(session.choices.first == preview)
        #expect(session.choices.contains(keys))
        #expect(session.handle(.enter) == preview)
    }
}

@Test(arguments: mixedCaseInputs)
func liveSpaceRespectsAPreferenceForRawInput(keys: String, preview: String) {
    var session = Composition(engine: Engine(), live: true)
    session.preferences = [keys: [keys: 800]]
    for character in keys { session.handle(.text(String(character))) }

    #expect(session.marked == preview)
    #expect(session.handle(.space) == keys + " ")
}

@Test(arguments: [Key.space, .up, .down], [false, true])
func liveConversionFindsARegisteredWordAcrossAnEnglishSplit(key: Key, offered: Bool) throws {
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    try "pingserver\t応答確認サーバー\n".write(to: file, atomically: true, encoding: .utf8)
    let engine = try Engine(dictionary: nil, userDictionary: file)
    var session = Composition(engine: engine, live: true)
    for character in "pingserv" { session.handle(.text(String(character))) }
    if offered {
        let split = Candidate(segments: [
            Segment(raw: "ping", text: "ping"), Segment(raw: "s", text: "擦"), Segment(raw: "erv", text: "エルブ"),
        ], cost: 0)
        session.offer([split], generation: session.generation)
        #expect(session.marked == split.text)
    }
    for character in "er" { session.handle(.text(String(character))) }

    if offered {
        #expect(session.marked.hasPrefix("ping"))
    } else {
        #expect(session.marked == "応答確認サーバー")
        var direct = session
        #expect(direct.handle(.enter) == "応答確認サーバー")
    }
    #expect(session.handle(key) == "")
    #expect(session.choices.first == "応答確認サーバー")
    #expect(session.handle(.enter) == "応答確認サーバー")
}

@Test(arguments: [
    ("githubactions", "GitHub Actions"),
    ("githubactions.yml", "githubactions.yml"),
    ("GitHubCopilot", "GitHubCopilot"),
    ("SomeObjectName", "SomeObjectName"),
    ("fetchUserDetails", "fetchUserDetails"),
    ("12github,", "12GitHub,"),
    ("12github.", "12GitHub."),
])
func liveSpaceCommitsEnglishAliasesAndLiterals(keys: String, expected: String) {
    var session = Composition(engine: Engine(), live: true)
    for character in keys { session.handle(.text(String(character))) }

    #expect(session.handle(.space) == expected + " ")
    #expect(session.choices.isEmpty)
}

@Test(arguments: [Key.space, .up, .down], [
    ("12github,", "12GitHub,", "12GitHub、", true),
    ("kyouhagithub,", "今日はGitHub,", "今日はGitHub、", false),
])
func liveChoicesKeepEnglishPunctuationUnlessAnExplicitChoiceWins(
    key: Key, example: (keys: String, marked: String, preferred: String, commitsOnSpace: Bool)
) {
    let (keys, marked, preferred, commitsOnSpace) = example
    var direct = Composition(engine: Engine(), live: true)
    var edited = direct
    for character in keys { direct.handle(.text(String(character))) }
    for character in "x" + keys { edited.handle(.text(String(character))) }
    edited.handle(.start)
    edited.handle(.forwardDelete)

    for prioritizesPreference in [false, true] {
        var typed = direct
        var corrected = edited
        if prioritizesPreference {
            typed.preferences = [keys: [preferred: 800]]
            corrected.preferences = typed.preferences
        }
        let commit = key == .space && commitsOnSpace && !prioritizesPreference ? marked + " " : ""
        #expect(typed.handle(key) == commit)
        #expect(corrected.handle(key) == commit)
        #expect(typed.choices == corrected.choices)
        if commit.isEmpty {
            #expect(typed.choices.first == (prioritizesPreference ? preferred : marked))
            #expect(typed.choices.count > 1)
        }
    }
}

@Test(arguments: [
    ("github,", "GitHub,", "GitHub、", true),
    ("kyouhagithub.", "今日はGitHub.", "今日はGitHub。", false),
    ("README.mdwoyomu(x).", "README.mdwoyomu(x).", "README.mdwoyomu(x)。", true),
])
func idleOffersKeepLiveEnglishPunctuation(keys: String, marked: String, alternate: String, commitsOnSpace: Bool) {
    let engine = Engine()
    var session = Composition(engine: engine, live: true)
    for character in keys { session.handle(.text(String(character))) }
    #expect(session.marked == marked)

    let generation = session.generation
    let offers = engine.candidates(keys, limit: Composition.searchLimit)
    #expect(offers.first?.text == alternate)
    session.offer(offers, generation: generation)
    #expect(session.marked == marked)

    var direct = session
    #expect(direct.handle(.enter) == marked)
    var f10 = session
    f10.handle(.function(10))
    #expect(f10.handle(.enter) == keys)

    var space = session
    #expect(space.handle(.space) == (commitsOnSpace ? marked + " " : ""))
    #expect(space.choices.first == (commitsOnSpace ? nil : marked))

    session.handle(.down)
    #expect(session.choices.first == marked)
    #expect(session.choices.contains(alternate))
    #expect(Set(offers.map(\.text)).isSubset(of: Set(session.choices)))
    let choices = session.choices
    session.offer(offers, generation: generation)
    #expect(session.choices == choices)
    session.handle(.escape)
    #expect(session.marked == marked)
}

@Test(arguments: [false, true])
func idleOffersHonorLearnedAndRegisteredPunctuation(registered: Bool) throws {
    let keys = "12github."
    let preferred = registered ? "登録したサービス。" : "12GitHub。"
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { if registered { try? FileManager.default.removeItem(at: file) } }
    if registered { try "\(keys)\t\(preferred)\n".write(to: file, atomically: true, encoding: .utf8) }
    let engine = try Engine(dictionary: nil, userDictionary: registered ? file : nil)
    var session = Composition(engine: engine, live: true)
    for character in keys { session.handle(.text(String(character))) }
    #expect(session.marked == "12GitHub.")

    if !registered { session.preferences = [keys: [preferred: 800]] }
    session.offer(engine.candidates(keys, limit: Composition.searchLimit), generation: session.generation)
    #expect(session.marked == preferred)
    #expect(session.handle(.enter) == preferred)
}

@Test func liveConversionKeepsJapaneseWordsAcrossAnEnglishPrefix() throws {
    let engine = try previewEngine("""
    ま\t0\t0\t500\t間
    まち\t0\t0\t600\t街
    まちじかん\t0\t0\t500\t待ち時間
    ひじ\t0\t0\t100\t肘
    ひ\t0\t0\t100\t日
    か\t0\t0\t500\t化
    じかん\t0\t0\t500\t時間
    は\t0\t0\t100\tは
    つかう\t0\t0\t500\t使う
    """, connections: "1\n0")

    for (input, expected) in [("machijikan", "待ち時間"), ("machatsukau", "macは使う")] {
        var session = Composition(engine: engine, live: true)
        for key in input { #expect(session.handle(.text(String(key))) == "") }
        #expect(session.marked == expected)
        var direct = session
        #expect(direct.handle(.enter) == expected)
        #expect(session.handle(.space) == "")
        #expect(session.choices.first == expected)
    }
}

@Test(arguments: [".", "。"], [false, true])
func liveConversionStartsAfterAFullStop(punctuation: String, eager: Bool) throws {
    let engine = try previewEngine("""
    ほん\t0\t0\t100\t本
    。\t0\t2\t100\t。
    たい\t0\t0\t700\tタイ
    たいしょう\t1\t0\t200\t対象
    しょう\t0\t1\t100\t小
    しょうねん\t0\t1\t100\t少年
    ねん\t0\t0\t300\t年
    ねんれい\t1\t0\t100\t年齢
    れ\t2\t0\t100\tれ
    """, connections: "3\n0\n0\n100\n500\n3000\n0\n0\n400\n0\n")
    for idleSearch in [false, true] {
        var session = Composition(engine: engine, live: true, autoCommit: false, eagerPreviewCandidates: eager)
        for key in "hon\(punctuation)taishounenrei\(punctuation)" {
            session.handle(.text(String(key)))
            if idleSearch {
                session.offer(engine.candidates(session.raw, limit: Composition.searchLimit), generation: session.generation)
            }
        }
        #expect(session.marked == "本。対象年齢。")
        #expect(session.candidates.first?.text == session.marked)
        var direct = session
        #expect(direct.handle(.enter) == "本。対象年齢。")
        #expect(session.handle(.space) == "")
        #expect(session.choices.first == "本。対象年齢。")
    }
}
