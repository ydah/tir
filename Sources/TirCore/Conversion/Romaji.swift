import Foundation

struct Romaji: Sendable {
    private struct Node: Sendable {
        var next: [Character: Int] = [:]
        var match: (String, Int)?
    }

    private let rules: [Node]
    private let asciiTransitions: [Int?]
    let prefixes: Set<String>

    init(tsv: String) {
        var table = [Node()]
        var prefixes = Set<String>()
        for row in tsv.split(whereSeparator: \.isNewline) {
            let fields = row.split(separator: "\t")
            guard fields.count >= 2 else { continue }
            let key = String(fields[0])
            let consumed = key.count - (fields.count > 2 ? fields[2].count : 0)
            guard consumed > 0 else { continue }
            var index = 0
            for (offset, character) in key.enumerated() {
                if offset > 0 { prefixes.insert(String(key.prefix(offset))) }
                let next = table[index].next[character] ?? table.count
                if next == table.count {
                    table[index].next[character] = next
                    table.append(Node())
                }
                index = next
            }
            table[index].match = (String(fields[1]), consumed)
        }
        rules = table
        asciiTransitions = (UInt8(0)..<128).map { table[0].next[Character(Unicode.Scalar($0))] }
        self.prefixes = prefixes
    }

    static let englishBoundary = Romaji(tsv: defaults)
    static let standard: Romaji = {
        var rows = defaults + "\n" + """
        z,\t‥
        zh\t←
        zj\t↓
        zk\t↑
        zl\t→
        z-\t〜
        z[\t『
        z]\t』
        fya\tふゃ
        fyu\tふゅ
        fyo\tふょ
        xwa\tゎ
        lwa\tゎ
        xka\tヵ
        lka\tヵ
        xke\tヶ
        lke\tヶ
        """
        for (prefix, base) in [("th", "て"), ("dh", "で"), ("vy", "ゔ")] {
            for (vowel, kana) in zip("aiueo", "ゃぃゅぇょ") {
                rows += "\n\(prefix)\(vowel)\t\(base)\(kana)"
            }
        }
        for (prefix, base) in [
            ("ts", "つ"), ("wh", "う"), ("tw", "と"), ("dw", "ど"),
            ("kw", "く"), ("gw", "ぐ"), ("sw", "す"), ("zw", "ず")
        ] {
            for (vowel, kana) in zip("aiueo", "ぁぃぅぇぉ") {
                if prefix == "ts", vowel == "u" { continue }
                let suffix = prefix == "wh" && vowel == "u" ? "" : String(kana)
                rows += "\n\(prefix)\(vowel)\t\(base)\(suffix)"
            }
        }
        return Romaji(tsv: rows)
    }()

    func startsWithSymbolShortcut(_ keys: [Character]) -> Bool {
        let shortcut = Self.standard.step(keys, at: 0, final: true)
        return shortcut.1 == 2 && shortcut.0.first?.isLetter == false
            && step(keys, at: 0, final: true) == shortcut
    }

    func step(_ keys: [Character], at i: Int, final: Bool) -> (String, Int) {
        let c = keys[i]
        guard let byte = c.asciiValue else { return (String(c), 1) }
        func isDigit(_ index: Int) -> Bool {
            guard index < keys.count, let byte = keys[index].asciiValue else { return false }
            return (48...57).contains(byte)
        }
        if (48...57).contains(byte) || (i == 0 && byte == UInt8(ascii: "-") && isDigit(1)) {
            var end = i + 1
            while end < keys.count {
                if isDigit(end) { end += 1 }
                else if ".,-".contains(keys[end]), isDigit(end + 1) { end += 2 }
                else { break }
            }
            return (String(keys[i..<end]), end - i)
        }
        if byte == UInt8(ascii: "n") {
            if i + 1 == keys.count { return (final ? "ん" : "n", 1) }
            if keys[i + 1] == "n", i + 2 < keys.count,
               "aiueo".contains(keys[i + 2])
                   || (keys[i + 2] == "y" && i + 3 < keys.count && "aiueo".contains(keys[i + 3])) {
                return ("ん", 1)
            }
        } else if i + 1 < keys.count, c == keys[i + 1], "bcdfghjklmpqrstvwxyz".contains(c) {
            return ("っ", 1)
        }
        guard var index = asciiTransitions[Int(byte)] else { return (String(c), 1) }
        var match = rules[index].match
        for character in keys[(i + 1)..<min(i + 4, keys.count)] {
            guard let next = rules[index].next[character] else { break }
            index = next
            if let value = rules[index].match { match = value }
        }
        return match ?? (String(c), 1)
    }

    private static let defaults: String = {
        var rows = """
        n\tん
        n'\tん
        nn\tん
        xn\tん
        shi\tし
        chi\tち
        tsu\tつ
        fu\tふ
        ji\tじ
        tch\tっ\tch
        xtu\tっ
        ltu\tっ
        xtsu\tっ
        ltsu\tっ
        ya\tや
        yu\tゆ
        yo\tよ
        wa\tわ
        wo\tを
        wi\tうぃ
        we\tうぇ
        ye\tいぇ
        .\t。
        ,\t、
        -\tー
        [\t「
        ]\t」
        z.\t…
        z/\t・
        """
        for (prefix, row) in [
            ("", "あいうえお"), ("k", "かきくけこ"), ("g", "がぎぐげご"),
            ("s", "さしすせそ"), ("z", "ざじずぜぞ"), ("t", "たちつてと"),
            ("d", "だぢづでど"), ("n", "なにぬねの"), ("h", "はひふへほ"),
            ("b", "ばびぶべぼ"), ("p", "ぱぴぷぺぽ"), ("m", "まみむめも"),
            ("r", "らりるれろ"), ("l", "ぁぃぅぇぉ"), ("x", "ぁぃぅぇぉ")
        ] {
            for (vowel, kana) in zip("aiueo", row) { rows += "\n\(prefix)\(vowel)\t\(kana)" }
        }
        for (prefix, base) in [
            ("ky","き"), ("gy","ぎ"), ("sy","し"), ("sh","し"), ("zy","じ"),
            ("j","じ"), ("jy","じ"), ("ty","ち"), ("ch","ち"), ("dy","ぢ"),
            ("ny","に"), ("hy","ひ"), ("by","び"), ("py","ぴ"), ("my","み"),
            ("ry","り"), ("ly",""), ("xy",""), ("f","ふ"), ("v","ゔ")
        ] {
            let small = prefix == "f" || prefix == "v" ? "ぁぃぅぇぉ" : "ゃぃゅぇょ"
            for (vowel, kana) in zip("aiueo", small) {
                if ["shi","ji","chi","fu"].contains(prefix + String(vowel)) { continue }
                let suffix = prefix == "v" && vowel == "u" ? "" : String(kana)
                rows += "\n\(prefix)\(vowel)\t\(base)\(suffix)"
            }
        }
        return rows
    }()
}

extension String {
    func kana(offset: Int) -> String {
        let range = offset > 0 ? 0x3041...0x3096 : 0x30A1...0x30F6
        var result = ""
        for scalar in unicodeScalars {
            let value = Int(scalar.value)
            result.unicodeScalars.append(range.contains(value) ? UnicodeScalar(value + offset)! : scalar)
        }
        return result
    }
}
