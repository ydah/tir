import Foundation

extension Composition {
    private static let dayOffsets = ["おととい": -2, "きのう": -1, "きょう": 0, "あした": 1, "あす": 1, "あさって": 2]

    static func calendarChoices(_ reading: String, now: Date = .now,
                                calendar: Calendar = Calendar(identifier: .gregorian)) -> [String] {
        if reading == "いま" {
            let hour = calendar.component(.hour, from: now)
            let minute = calendar.component(.minute, from: now)
            return [String(format: "%02d:%02d", hour, minute), String(format: "%d時%02d分", hour, minute)]
        }
        guard let offset = dayOffsets[reading], let date = calendar.date(byAdding: .day, value: offset, to: now) else {
            return []
        }
        let parts = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day, let weekday = parts.weekday else {
            return []
        }
        let symbol = ["日", "月", "火", "水", "木", "金", "土"][weekday - 1]
        return ["\(year)年\(month)月\(day)日", String(format: "%04d-%02d-%02d", year, month, day),
                "\(month)月\(day)日（\(symbol)）"]
    }
}
