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

@Test(arguments: [false, true], [false, true])
func calendarChoicesOfferClockFormatsOnSpace(live: Bool, dictionary: Bool) throws {
    let engine = try dictionary ? previewEngine("""
    ごぜん\t0\t0\t100\t午前
    にちじ\t0\t0\t100\t日時
    にょじ\t0\t0\t100\t如寺
    ご\t0\t0\t100\tご
    ごさん\t0\t0\t100\t誤算
    じ\t0\t0\t100\t時
    は\t0\t0\t100\tは
    ちじ\t0\t0\t100\t知事
    ごぜ\t0\t0\t100\t瞽女
    ごじはん\t0\t0\t100\t五時半
    から\t0\t0\t100\tから
    に\t0\t0\t100\tに
    いく\t0\t0\t100\t行く
    ぶじ\t0\t0\t100\t無事
    じゅんび\t0\t0\t100\t準備
    でんしゃ\t0\t0\t100\t電車
    すぎた\t0\t0\t100\t過ぎた
    こーひー\t0\t0\t100\tコーヒー
    です\t0\t0\t100\tです
    """) : Engine()
    for (keys, formats) in [
        ("gozen'ichiji", ["午前1時", "01:00"]),
        ("gozenichiji", ["午前1時", "01:00"]),
        ("gozennichiji", ["午前1時", "01:00"]),
        ("gozennichijiippun", ["午前1時1分", "01:01"]),
        ("gozenniji", ["午前2時", "02:00"]),
        ("gozen'niji", ["午前2時", "02:00"]),
        ("gozen'yoji", ["午前4時", "04:00"]),
        ("gozenyoji", ["午前4時", "04:00"]),
        ("gozennyoji", ["午前4時", "04:00"]),
        ("gozennyojihan", ["午前4時半", "04:30"]),
        ("gozenhachiji", ["午前8時", "08:00"]),
        ("gogosanjihan", ["午後3時半", "15:30"]),
        ("nijijuugofun", ["2時15分", "02:15"]),
        ("juuhachijigofun", ["18時5分", "18:05"]),
        ("gogosanjigoro", ["午後3時ごろ", "15:00ごろ"]),
        ("gogosanjigoroni", ["午後3時ごろに", "15:00ごろに"]),
        ("gogosanjigoroniiku", dictionary ? ["午後3時ごろに行く", "15:00ごろに行く"] : ["午後3時ごろにいく", "15:00ごろにいく"]),
        ("gozenhachijimae", ["午前8時前", "08:00前"]),
        ("gozenhachijimaeni", ["午前8時前に", "08:00前に"]),
        ("gogosanjihansugi", ["午後3時半過ぎ", "15:30過ぎ"]),
        ("gogosanjigofungoro.", ["午後3時5分ごろ。", "15:05ごろ。"]),
        ("gozenhachijikara", ["午前8時から", "08:00から"]),
        ("gozenichijidesu", ["午前1時です", "01:00です"]),
        ("gojihan.", ["5時半。", "05:30。"]),
        ("gogosanjiniiku", dictionary ? ["午後3時に行く", "15:00に行く"] : ["午後3時にいく", "15:00にいく"]),
        ("gogosanjinibujinitsuku", dictionary ? ["午後3時に無事につく", "15:00に無事につく"] : ["午後3時にぶじにつく", "15:00にぶじにつく"]),
        ("gogosanjinijunbisuru", dictionary ? ["午後3時に準備する", "15:00に準備する"] : ["午後3時にじゅんびする", "15:00にじゅんびする"]),
        ("gozenhachijinodensya", dictionary ? ["午前8時の電車", "08:00の電車"] : ["午前8時のでんしゃ", "08:00のでんしゃ"]),
        ("gogosanjiwosugita", dictionary ? ["午後3時を過ぎた", "15:00を過ぎた"] : ["午後3時をすぎた", "15:00をすぎた"]),
        ("gogosanjinifunmade", ["午後3時2分まで", "15:02まで"]),
        ("gogosanjini.", ["午後3時に。", "15:00に。"]),
        ("gogosanjiniko-hi-", dictionary ? ["午後3時にコーヒー", "15:00にコーヒー"] : ["午後3時にこーひー", "15:00にこーひー"]),
        ("gogosanjiha", ["午後3時は", "15:00は"]),
        ("gogosanjide", ["午後3時で", "15:00で"]),
        ("8:05", ["8時5分"]), ("12:30", ["12時30分"]),
    ] {
        var session = Composition(engine: engine, live: live)
        session.sessionLearning = true
        for key in keys { session.handle(.text(String(key))) }
        let first = try #require(session.candidates.first?.text)
        if keys.contains(":") { #expect(first == keys) }
        #expect(session.choices.isEmpty)
        var direct = session
        #expect(direct.handle(.enter) == (live ? session.marked : engine.reading(keys)))
        session.handle(.space)
        #expect(Array(session.choices.prefix(1 + formats.count)) == [first] + formats, Comment(rawValue: keys))
        #expect(session.handle(.text("2")) == formats[0], Comment(rawValue: keys))
        #expect(session.preferences.isEmpty)
    }
    for keys in ["gojini", "gozenhachijikan", "gogosanjinifunkan", "gogosanjinijuugofunkan",
                 "gogosanjinifunjuubyou", "gogosanjinijuppunkannoshigoto",
                 "gogosanjinijuuppunkan", "gogosanjihachijuuppunkan",
                 "gogosanjimaegami", "gogosanjisugimoto", "gogosanjiSUGI", "gogosanjigoronintendo",
                 "gogosanjigorogoro", "gogosanjimaeda", "gogosanjisugiru", "gogosanjigoro.io",
                 "gogosanjini.io", "gogosanjini.ai.", "gogosanjini.java", "gogosanjini.md",
                 "gogosanjini/foo", "gogosanjini-foo", "https://gogosanji.net"] {
        var session = Composition(engine: engine, live: live)
        session.handle(.text(keys))
        session.handle(.space)
        #expect(!session.choices.contains { $0.contains(":") && !$0.contains("://") }, Comment(rawValue: keys))
    }
}

@Test func calendarChoicesRequireAnUnambiguousClockReading() {
    for (reading, expected) in [
        ("れいじいっぷん", ["0時1分", "00:01"]), ("ごごれいじろっぷん", ["午後0時6分", "12:06"]),
        ("よじじゅっぷん", ["4時10分", "04:10"]), ("しちじじっぷん", ["7時10分", "07:10"]),
        ("くじじゅういっぷん", ["9時11分", "09:11"]), ("じゅうじさんじゅっぷん", ["10時30分", "10:30"]),
        ("にじゅうさんじごじゅうきゅうふん", ["23時59分", "23:59"]),
        ("ごぜんじゅうにじ", ["午前12時"]), ("ごごじゅうにじはん", ["午後12時半"]),
        ("00:00", ["0時0分"]), ("23:59", ["23時59分"]),
    ] {
        #expect(Composition.calendarChoices(reading) == expected)
    }
    for reading in ["にじ", "くじ", "ごじ", "ごぜんじ", "じはん", "ごごさんじに", "よじはんから",
                    "いちじいちぷん", "いちじろくじゅっぷん", "ごごじゅうさんじ", "にじゅうよじはん",
                    "24:00", "8:60", "8:5", "012:30", "12:30:00", "8:05-9:05", "１２:３０", "host:80"] {
        #expect(Composition.calendarChoices(reading).isEmpty)
    }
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

@Test(arguments: [false, true])
func calendarChoicesPreserveWordsAfterAnHourParticle(live: Bool) throws {
    let engine = try previewEngine("""
    に\t0\t0\t100\tに
    ふんご\t0\t0\t10\t分後
    ふんとう\t0\t0\t100\t奮闘
    ふんきゅう\t0\t0\t100\t紛糾
    びょう\t0\t0\t100\t病
    ふんすい\t0\t0\t100\t噴水
    ふんばる\t0\t0\t100\t踏ん張る
    ふんしつ\t0\t0\t100\t紛失
    の\t0\t0\t100\tの
    まえ\t0\t0\t100\t前
    で\t0\t0\t100\tで
    まつ\t0\t0\t100\t待つ
    み\t0\t0\t100\t味
    みる\t0\t0\t100\t見る
    """)
    for (keys, formats) in [
        ("gogosanjinifunsuinomaedematsu", ["午後3時に噴水の前で待つ", "15:00に噴水の前で待つ"]),
        ("gogosanjinifunbaru", ["午後3時に踏ん張る", "15:00に踏ん張る"]),
        ("gogosanjinifuntousuru", ["午後3時に奮闘する", "15:00に奮闘する"]),
        ("gozenhachijinifunshitsushita", ["午前8時に紛失した", "08:00に紛失した"]),
    ] {
        var session = Composition(engine: engine, live: live)
        for key in keys { session.handle(.text(String(key))) }
        let first = try #require(engine.candidates(keys).first?.text)
        #expect(session.choices.isEmpty)
        var direct = session
        #expect(direct.handle(.enter) == (live ? session.marked : engine.reading(keys)))
        session.handle(.space)
        #expect(Array(session.choices.prefix(3)) == [first] + formats, Comment(rawValue: keys))
        #expect(session.handle(.text("2")) == formats[0], Comment(rawValue: keys))
    }

    for (keys, suffix) in [
        ("gogosanjinifungoni", "に分後に"),
        ("gogosanjinifuntoumiwomiru", "に奮闘味を見る"),
        ("gogosanjinifunkyuubyoudesu", "に紛糾病です"),
    ] {
        var session = Composition(engine: engine, live: live)
        session.handle(.text(keys))
        session.handle(.space)
        #expect(session.choices.first?.hasSuffix(suffix) == true, Comment(rawValue: keys))
        #expect(!session.choices.contains { $0.hasPrefix("15:00") }, Comment(rawValue: keys))
    }

    var ambiguous = Composition(engine: engine, live: live)
    ambiguous.handle(.text("gogosanjinifuntoutsu"))
    let prefix = [Segment(raw: "gogosanji", text: "午後三時"), Segment(raw: "ni", text: "に")]
    let hour = Candidate(segments: prefix + [
        Segment(raw: "funtou", text: "奮闘"), Segment(raw: "tsu", text: "つ"),
    ], cost: 0)
    let minute = Candidate(segments: prefix + [
        Segment(raw: "fun", text: "分"), Segment(raw: "to", text: "と"), Segment(raw: "utsu", text: "打つ"),
    ], cost: 1)
    ambiguous.offer([hour, minute], generation: ambiguous.generation)
    ambiguous.handle(.space)
    #expect(Array(ambiguous.choices.prefix(2)) == [hour.text, minute.text])
}
