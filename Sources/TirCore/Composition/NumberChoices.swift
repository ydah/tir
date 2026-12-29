import Foundation

extension Composition {
    static func numberChoices(_ raw: String) -> [String] {
        guard let first = raw.utf8.first, (48...57).contains(first) || first == UInt8(ascii: "-") else { return [] }
        // Japanese spell-out falls back to Arabic numerals at 10^18.
        guard let match = raw.wholeMatch(of: /(-?)(0|[1-9][0-9]{0,17})(?:\.([0-9]{1,18}))?/) else { return [] }
        let (_, sign, whole, fraction) = match.output
        let number = NSDecimalNumber(string: String(whole))
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        var choices = [String]()
        formatter.numberStyle = .decimal
        if whole.count > 3, let grouped = formatter.string(from: number) {
            choices.append(String(sign) + grouped + (fraction.map { "." + $0 } ?? ""))
        }
        formatter.numberStyle = .spellOut
        if let kanji = formatter.string(from: number) {
            let digits = Array("〇一二三四五六七八九")
            let tail = fraction.map { "点" + String($0.utf8.map { digits[Int($0 - 48)] }) } ?? ""
            choices.append((sign.isEmpty ? "" : "マイナス") + kanji + tail)
        }
        if let wide = raw.applyingTransform(.fullwidthToHalfwidth, reverse: true) { choices.append(wide) }
        return choices
    }
}
