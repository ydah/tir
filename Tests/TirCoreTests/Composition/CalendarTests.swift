import Foundation
import Testing
@testable import TirCore

@Test func calendarChoicesPreserveRankedWordsAndSkipLearning() throws {
    for live in [false, true] {
        var session = Composition(engine: Engine(), live: live)
        session.sessionLearning = true
        session.handle(.text("kyou"))
        #expect(session.handle(.enter) == (live ? "今日" : "きょう"))

        session.handle(.text("kyou"))
        let words = ["京", "今日"].map { Candidate(segments: [Segment(raw: "kyou", text: $0)], cost: 0) }
        session.offer(words, generation: session.generation)
        #expect(session.choices.isEmpty)
        session.handle(.space)
        try #require(session.choices.count == 5)
        #expect(session.marked == "京")
        #expect(session.choices.last == "今日")
        let date = session.choices[1]
        #expect(date.hasSuffix("日"))
        #expect(session.handle(.text("2")) == date)

        session.handle(.text("kyou"))
        session.offer(words + [Candidate(segments: [Segment(raw: "kyou", text: date)], cost: 0)],
                      generation: session.generation)
        session.handle(.space)
        #expect(session.marked == "京")
        #expect(session.choices.filter { $0 == date }.count == 1)
        session.handle(.escape)
        #expect(session.choices.isEmpty)
    }
}

@Test func calendarChoicesOnlyAppearForWholeReadingsOnConversion() throws {
    var session = Composition(engine: Engine())
    session.handle(.text("kyouha"))
    let words = session.candidates.map(\.text)
    session.handle(.space)
    #expect(session.choices == words)
    session.restore("ima", undo: false)
    let ordinary = session.choices
    session.restore("ima")
    try #require(session.choices.count == ordinary.count + 2)
    #expect(session.choices.first == ordinary.first)
    #expect(session.choices[1].contains(":"))
    #expect(session.choices[2].hasSuffix("分"))
    #expect(session.choices.dropFirst(3) == ordinary.dropFirst())
}

@Test func calendarChoicesUseLocalCalendarDaysAndMinutes() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
    let now = try #require(calendar.date(from: DateComponents(year: 2024, month: 12, day: 31, hour: 8, minute: 3)))
    let examples = [
        "おととい": ["2024年12月29日", "2024-12-29", "12月29日（日）"],
        "きのう": ["2024年12月30日", "2024-12-30", "12月30日（月）"],
        "きょう": ["2024年12月31日", "2024-12-31", "12月31日（火）"],
        "あした": ["2025年1月1日", "2025-01-01", "1月1日（水）"],
        "あす": ["2025年1月1日", "2025-01-01", "1月1日（水）"],
        "あさって": ["2025年1月2日", "2025-01-02", "1月2日（木）"],
        "いま": ["08:03", "8時03分"],
    ]
    for (reading, choices) in examples {
        #expect(Composition.calendarChoices(reading, now: now, calendar: calendar) == choices)
    }
    let fallBack = try #require(calendar.date(from: DateComponents(year: 2024, month: 11, day: 3, minute: 30)))
    #expect(Composition.calendarChoices("あした", now: fallBack, calendar: calendar).first == "2024年11月4日")
    #expect(Composition.calendarChoices("らいしゅうげつよう", now: fallBack, calendar: calendar).first == "2024年11月4日")
}

@Test func calendarChoicesUseMondayBasedWeeks() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
    let sunday = try #require(calendar.date(from: DateComponents(year: 2023, month: 12, day: 31, hour: 23)))
    let examples = [
        "せんしゅうのかよう": "2023-12-19", "こんしゅうすいようび": "2023-12-27",
        "こんしゅうのにちようび": "2023-12-31", "らいしゅうげつよう": "2024-01-01",
        "らいしゅうもくようび": "2024-01-04", "さらいしゅうきんよう": "2024-01-12",
        "さらいしゅうのどようび": "2024-01-13",
    ]
    for (reading, iso) in examples {
        #expect(Composition.calendarChoices(reading, now: sunday, calendar: calendar).contains(iso))
    }
    for reading in ["げつようび", "きにょう", "らいしゅう", "らいしゅうげつ", "らいしゅうののげつよう", "らいしゅうげつようびに"] {
        #expect(Composition.calendarChoices(reading).isEmpty)
    }
}

@Test(arguments: [false, true], [
    ("raishuunogetsuyoubi", "（月）"), ("raishuunokinyoubi", "（金）"), ("saraisyuunokinyou", "（金）"),
])
func calendarChoicesOfferRelativeWeekdaysOnSpace(live: Bool, example: (input: String, weekday: String)) throws {
    var session = Composition(engine: Engine(), live: live)
    for key in example.input { session.handle(.text(String(key))) }
    var direct = session
    #expect(direct.handle(.enter) == session.marked)
    #expect(session.choices.isEmpty)
    session.handle(.space)
    try #require(session.choices.count >= 4)
    #expect(session.choices[1].hasSuffix("日"))
    #expect(session.choices[2].contains("-"))
    let date = session.choices[3]
    #expect(date.hasSuffix(example.weekday))
    #expect(session.handle(.text("4")) == date)
}

@Test func calendarChoicesKeepUserDictionaryFirstAndAllowLaterPages() throws {
    let user = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: user) }
    try "きょう\t強力\n".write(to: user, atomically: true, encoding: .utf8)
    var session = Composition(engine: try Engine(dictionary: nil, userDictionary: user))
    session.sessionLearning = true
    session.handle(.text("kyou"))
    let words = session.candidates.map(\.text)
    session.handle(.space)
    #expect(session.marked == "強力")
    #expect(session.choices.dropFirst(4) == words.dropFirst())
    let more = Candidate(segments: [Segment(raw: "kyou", text: "卿")], cost: 0)
    session.extend([more, more], generation: session.generation)
    #expect(session.choices.last == "卿")
    try #require(session.choices.count > Composition.pageSize)
    session.handle(.pageDown)
    #expect(session.marked == session.choices[Composition.pageSize])
    session.handle(.pageUp)
    let other = session.choices[4]
    #expect(session.handle(.text("5")) == other)
    session.handle(.text("kyou"))
    session.handle(.space)
    #expect(session.marked == other)
}
