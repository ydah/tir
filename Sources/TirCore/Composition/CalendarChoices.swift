import Foundation

extension Composition {
    private static let dayOffsets = ["おととい": -2, "きのう": -1, "きょう": 0, "あした": 1, "あす": 1, "あさって": 2]
    private static let weekdayOffsets: [String: Int] = {
        let weeks = ["せんしゅう": -1, "こんしゅう": 0, "らいしゅう": 1, "さらいしゅう": 2]
        // Typing kinyou with one n yields きにょう.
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
        guard let offset, let date = calendar.date(byAdding: .day, value: offset, to: now) else { return [] }
        let parts = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day, let weekday = parts.weekday else {
            return []
        }
        let symbol = ["日", "月", "火", "水", "木", "金", "土"][weekday - 1]
        return ["\(year)年\(month)月\(day)日", String(format: "%04d-%02d-%02d", year, month, day),
                "\(month)月\(day)日（\(symbol)）"]
    }
}
