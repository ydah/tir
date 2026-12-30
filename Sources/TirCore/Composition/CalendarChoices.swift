import Foundation

extension Composition {
    private static let dayOffsets = ["おととい": -2, "きのう": -1, "きょう": 0, "あした": 1, "あす": 1, "あさって": 2]
    private static let weekdayOffsets: [String: Int] = {
        let weeks = ["せんしゅう": -1, "こんしゅう": 0, "らいしゅう": 1, "さらいしゅう": 2]
        let days = ["げつよう": 0, "かよう": 1, "すいよう": 2, "もくよう": 3,
                    "きんよう": 4, "きにょう": 4, "どよう": 5, "にちよう": 6]
        var offsets = [String: Int]()
        for (week, index) in weeks {
            for (name, day) in days {
                let offset = index * 7 + day
                for reading in [week + name, week + "の" + name] {
                    offsets[reading] = offset
                    offsets[reading + "び"] = offset
                }
            }
        }
        return offsets
    }()

    private static let hourReadings = Engine.dateNumbers.filter { !$0.key.isEmpty && $0.value <= 23 }
        .merging(["れい": 0, "ぜろ": 0]) { existing, _ in existing }
    private static let spokenClockPrefixes = Dictionary(grouping: hourReadings.keys.map { $0 + "じ" }
        + ["ごぜん", "ごご"]) { $0.first! }

    static func hasSpokenClockPrefix(_ reading: String) -> Bool {
        guard let first = reading.first, let prefixes = spokenClockPrefixes[first] else { return false }
        return prefixes.contains { reading.hasPrefix($0) }
    }

    private static let minuteReadings: [String: Int] = {
        let units = ["いっぷん": 1, "にふん": 2, "さんぷん": 3, "よんぷん": 4, "ごふん": 5,
                     "ろっぷん": 6, "ななふん": 7, "はっぷん": 8, "はちふん": 8, "きゅうふん": 9]
        var minutes = ["": 0, "れいふん": 0, "ぜろふん": 0, "はん": 30]
        for (tens, value) in Engine.dateNumbers where value < 60 && value.isMultiple(of: 10) {
            for (unit, digit) in units { minutes[tens + unit] = value + digit }
            if value > 0 {
                let prefix = String(tens.dropLast("じゅう".count))
                minutes[prefix + "じゅっぷん"] = value
                minutes[prefix + "じっぷん"] = value
            }
        }
        return minutes
    }()

    static func clockChoices(_ reading: String) -> [String] {
        if let time = Engine.numericTime(reading), time.end == reading.utf8.count {
            return ["\(time.hour)時\(time.minute)分"]
        }
        guard reading.hasSuffix("じ") || reading.hasSuffix("はん") || reading.hasSuffix("ふん") || reading.hasSuffix("ぷん"),
              let match = reading.wholeMatch(of: /(ごぜん|ごご)?(.+?)じ(?!ゅ)(.*)/) else { return [] }
        let (_, period, hours, minutes) = match.output
        guard period != nil || !minutes.isEmpty,
              let hour = hourReadings[String(hours)],
              period == nil || hour <= 12, let minute = minuteReadings[String(minutes)] else { return [] }
        let prefix = period.map { $0 == "ごぜん" ? "午前" : "午後" } ?? ""
        let suffix = minutes.isEmpty ? "" : minutes == "はん" ? "半" : "\(minute)分"
        let text = "\(prefix)\(hour)時\(suffix)"
        if period != nil && hour == 12 { return [text] }
        return [text, String(format: "%02d:%02d", period == "ごご" ? hour + 12 : hour, minute)]
    }

    static func calendarChoices(_ reading: String, now: Date = .now,
                                calendar: Calendar = Calendar(identifier: .gregorian)) -> [String] {
        if reading == "いま" {
            let hour = calendar.component(.hour, from: now)
            let minute = calendar.component(.minute, from: now)
            return [String(format: "%02d:%02d", hour, minute), String(format: "%d時%02d分", hour, minute)]
        }
        let offset = dayOffsets[reading] ?? weekdayOffsets[reading].map { day in
            // Gregorian weekdays start at Sunday = 1. Count from Monday = 0.
            day - (calendar.component(.weekday, from: now) + 5) % 7
        }
        guard let offset else { return clockChoices(reading) }
        guard let date = calendar.date(byAdding: .day, value: offset, to: now) else { return [] }
        let parts = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day, let weekday = parts.weekday else {
            return []
        }
        let symbol = ["日", "月", "火", "水", "木", "金", "土"][weekday - 1]
        return ["\(year)年\(month)月\(day)日", String(format: "%04d-%02d-%02d", year, month, day),
                "\(month)月\(day)日（\(symbol)）"]
    }
}
