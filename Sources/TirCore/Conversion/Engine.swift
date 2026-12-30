import Foundation

extension Mozc {
    struct Lookups: Sendable {
        struct Entry: Sendable {
            let matches: (words: [Word], hasLonger: Bool)
            fileprivate let rules: Engine.LexicalRules?
        }

        private var values: [Reading: Entry] = [:]

        mutating func entry(_ reading: String, in dictionary: Mozc) -> Entry {
            let key = Reading(text: reading)
            if let entry = values[key] { return entry }
            let matches = dictionary.words(reading)
            let entry = Entry(matches: matches, rules: matches.words.isEmpty ? nil : Engine.lexicalRules[reading])
            if values.count < 512 { values[key] = entry }
            return entry
        }

        mutating func words(_ reading: String, in dictionary: Mozc) -> (words: [Word], hasLonger: Bool) {
            entry(reading, in: dictionary).matches
        }
    }
}

public struct Engine: Converter {
    static let conversionLimit = 256
    public var englishBias = 0
    private var romaji = Romaji.standard
    private var dictionary: Mozc?
    private var aiNoun: Word?
    private var user: [String: [String]] = [:]
    private var userScanLengths: [Unicode.Scalar: Int] = [:]

    public init() {}

    public init(dictionary: URL?, userDictionary: URL?) throws {
        if let dictionary {
            let mozc = try Mozc(dictionary)
            self.dictionary = mozc
            romaji = mozc.romaji
            if mozc.hasConnections {
                aiNoun = mozc.words("えーあい").words.first { $0.text == "エーアイ" }
            }
        }
        if let userDictionary {
            let data = try Data(contentsOf: userDictionary)
            let utf16 = data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF])
            guard !utf16 || data.count.isMultiple(of: 2),
                  let contents = String(data: data, encoding: utf16 ? .utf16 : .utf8),
                  !contents.utf8.contains(0) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            for line in contents.split(whereSeparator: \.isNewline) where !line.hasPrefix("#") {
                let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
                guard fields.count >= 2, !fields[0].isEmpty, !fields[1].isEmpty else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                let reading = String(fields[0]).lowercased().kana(offset: -96)
                user[reading, default: []].append(String(fields[1]))
                let scalars = reading.decomposedStringWithCanonicalMapping.unicodeScalars
                if let first = scalars.first {
                    userScanLengths[first] = max(userScanLengths[first, default: 0], scalars.count)
                }
            }
        }
    }

    public func reading(_ input: String, final: Bool = true) -> String {
        let original = Array(input)
        let keys = normalized(input, characters: original)
        let call = input.utf8.contains(UInt8(ascii: "(")) ? callIdentifier(in: original) : nil
        if let identifier = call ?? shortcutIdentifier(in: original, keys: keys) {
            return String(original[identifier]) + reading(original, keys: keys, final: final, startingAt: identifier.upperBound)
        }
        return reading(original, keys: keys, final: final)
    }

    private func reading(_ original: [Character], keys: [Character], final: Bool = true, startingAt: Int = 0,
                         onSeparatedGlide: (Int) -> Void = { _ in }) -> String {
        var result = ""
        var i = startingAt
        while i < keys.count {
            let (kana, count) = romaji.step(keys, at: i, final: final)
            if count == 1, original[i] != keys[i], keys[i].isASCII, kana == String(keys[i]) {
                result.append(original[i])
            } else {
                result += kana
            }
            i += count
            if kana == "ん", count == 1, keys[i - 1] == "n", i + 2 < keys.count,
               keys[i] == "n", keys[i + 1] == "y", "auo".contains(keys[i + 2]),
               !keepsContractedGlide(after: result, in: keys, at: i) {
                onSeparatedGlide(i)
                i += 1
            }
        }
        return result
    }

    private func normalized(_ input: String, characters: [Character]) -> [Character] {
        if input.utf8.allSatisfy({ $0 < 128 && !(65...90).contains($0) }) { return characters }
        return characters.map { character in
            guard let byte = character.asciiValue else { return Character(String(character).kana(offset: -96)) }
            return (65...90).contains(byte) ? Character(Unicode.Scalar(byte + 32)) : character
        }
    }

    public func completion(_ input: String) -> String? {
        let prefix = input.lowercased()
        guard !prefix.isEmpty else { return nil }
        if let entry = Self.englishEntries.first(where: { $0.key.count > prefix.count && $0.key.hasPrefix(prefix) }) {
            return entry.text
        }

        guard (4...32).contains(input.utf8.count), input.utf8.allSatisfy({ (97...122).contains($0) }),
              Self.englishWords[input] == nil, registeredWords(for: input).isEmpty else { return nil }
        var letters = Array(input)
        var match: String?
        for i in letters.indices.dropFirst() where letters[i - 1] != letters[i] {
            letters.swapAt(i - 1, i)
            defer { letters.swapAt(i - 1, i) }
            if let word = Self.englishWords[String(letters)] {
                guard match == nil else { return nil }
                match = word.text
            }
        }
        return match
    }

    static func isPreviewFragment(_ segment: Segment) -> Bool {
        if segment.text == "っ" || segment.text == "ッ" { return true }
        if let first = segment.raw.utf8.first, (65...90).contains(first),
           productIdentifiers[segment.raw] == segment.text { return true }
        return segment.raw == segment.text
            && segment.raw.utf8.allSatisfy { (65...90).contains($0) || (97...122).contains($0) }
            && englishWords[segment.raw.lowercased()] == nil
    }

    func isIncompleteMora(_ input: String) -> Bool {
        romaji.prefixes.contains(input.lowercased())
    }

    func hasRomajiPair(_ first: Character, _ second: Character) -> Bool {
        romaji.step([first, second], at: 0, final: true).1 == 2
    }

    var hasUserEntries: Bool { !user.isEmpty }

    func registeredWords(for input: String) -> [String] {
        guard hasUserEntries else { return [] }
        let original = Array(input)
        let keys = normalized(input, characters: original)
        let literal = String(keys)
        if shortcutIdentifier(in: original, keys: keys) != nil { return user[literal, default: []] }
        let kana = reading(keys, keys: keys)
        return literal == kana ? user[literal, default: []] : user[literal, default: []] + user[kana, default: []]
    }

    func readingCorrections(_ reading: String, for raw: String) -> [String] {
        guard let dictionary, raw.utf8.allSatisfy({
            $0 >= 128 || (97...122).contains($0) || $0 == UInt8(ascii: "'") || $0 == UInt8(ascii: "-")
        }) else { return [] }
        let exact = dictionary.readingCorrections(reading)
        guard exact.isEmpty, raw.utf8.count <= Self.conversionLimit, raw.contains("nn"),
              raw.utf8.allSatisfy({ (97...122).contains($0) }) else { return exact }
        var keys = Array(raw)
        var i = 0
        // shortcut: try one nasal separator at a time, expand only if compound corrections need multiple.
        while i + 2 < keys.count {
            let (kana, count) = romaji.step(keys, at: i, final: true)
            i += count
            guard kana == "ん", count == 1, keys[i - 1] == "n", keys[i] == "n" else { continue }
            let next = keys[i + 1]
            guard "aiueo".contains(next)
                    || (next == "y" && i + 2 < keys.count && "aiueo".contains(keys[i + 2])) else { continue }
            keys[i] = "'"
            defer { keys[i] = "n" }
            guard romaji.step(keys, at: i - 1, final: true) == ("ん", 2) else { continue }
            let alternate = self.reading(keys, keys: keys)
            if alternate == reading { continue }
            let spellings = dictionary.readingCorrections(alternate)
            if !spellings.isEmpty { return spellings }
        }
        return []
    }

    func isReadingFallback(_ candidate: Candidate) -> Bool {
        guard dictionary == nil, candidate.segments.count == 1, let segment = candidate.segments.first
        else { return false }
        let kana = reading(segment.raw)
        return segment.text == kana && user[kana]?.contains(kana) != true
            && user[segment.raw.lowercased().kana(offset: -96)]?.contains(kana) != true
    }

    func hasLiteralWord(_ input: String, cost: Int, lookups: inout Mozc.Lookups?) -> Bool {
        if registeredWords(for: input).contains(input) { return true }
        guard let dictionary, input.utf8.contains(where: { $0 >= 128 }) else { return false }
        let kana = reading(input)
        let matches = lookups?.words(kana, in: dictionary) ?? dictionary.words(kana)
        return dictionary.withConnectionMatrix { matrix, width in
            let costs = ConnectionCosts(matrix: matrix, width: width)
            return matches.words.contains { $0.text == input && costs.standalone($0) <= cost }
        }
    }

    static func isPreviewEnglishWord(_ input: Substring) -> Bool {
        let keys = input.lowercased()
        return englishWords[keys] != nil || englishPrefixes.contains(keys)
    }

    fileprivate struct Edge: Sendable {
        let end: Int
        var word: Word

        func segment(from start: Int, in raw: [Character], input: String) -> Segment {
            let source = start == 0 && end == raw.count ? input : String(raw[start..<end])
            return Segment(raw: source, text: word.text)
        }
    }

    public func lattice(_ input: String, context: String = "") -> [[Candidate]] {
        var lookups: Mozc.Lookups?
        let (raw, graph) = edges(input, context: context, lookups: &lookups)
        return graph.enumerated().map { start, row in
            row.map { Candidate(segments: [$0.segment(from: start, in: raw, input: input)], cost: $0.word.cost) }
        }
    }

    private static let japaneseParticles = ["は", "が", "を", "に", "で", "へ", "と", "の", "も", "から", "まで"]
    static func isParticle(_ text: String) -> Bool {
        japaneseParticles.contains(text)
    }

    private static let nasalGlides = ["にゃ": "や", "にゅ": "ゆ", "にょ": "よ"]
    private static let nasalVowels: [Character: (String, String)] = [
        "a": ("な", "あ"), "i": ("に", "い"), "u": ("ぬ", "う"), "e": ("ね", "え"), "o": ("の", "お"),
    ]

    private static func isNasalBoundary(at index: Int, in keys: [Character], part: String, length: Int) -> Bool {
        guard length > 1, keys[index] == "n", keys[index - 1] != "n" else { return false }
        let next = keys[index + 1]
        return (length == 2 && "aiueo".contains(next))
            || (length == 3 && next == "y" && nasalGlides[part] != nil)
    }

    private func hasWordContinuation(at start: Int, in keys: [Character], startingWith prefix: String = "",
                                     allowPrefix: Bool = false, minimumSteps: Int = 4,
                                     words: (String) -> (words: [Word], hasLonger: Bool)) -> Bool {
        if !prefix.isEmpty {
            let matches = words(prefix)
            if minimumSteps == 0 && !matches.words.isEmpty { return true }
            guard matches.hasLonger else { return false }
            if start == keys.count { return allowPrefix }
        }
        var reading = prefix
        var end = start
        var steps = 0
        while end < keys.count, end - start < 64 {
            let (part, length) = romaji.step(keys, at: end, final: true)
            if part.utf8.allSatisfy({ $0 < 128 }) {
                return allowPrefix && romaji.prefixes.contains(String(keys[end...]))
                    && (reading.isEmpty || words(reading).hasLonger)
            }
            reading += part
            end += length
            steps += 1
            if steps < minimumSteps && !allowPrefix { continue }
            let matches = words(reading)
            if steps >= minimumSteps && !matches.words.isEmpty { return true }
            if !matches.hasLonger { break }
            if allowPrefix && end == keys.count { return true }
        }
        return false
    }

    func joinsPreviewWord(_ tail: String, stem: String = "", appending text: String, allowPrefix: Bool = false,
                          lookups: inout Mozc.Lookups?) -> Bool {
        guard let dictionary else { return false }
        let input = stem + tail
        var kana = reading(input, final: false)
        if allowPrefix, kana.last?.isASCII == true {
            let unfinished = kana.reversed().prefix { $0.isASCII && $0.isLetter }
            guard isIncompleteMora(String(unfinished.reversed())) else { return false }
            kana.removeLast(unfinished.count)
        }
        guard !kana.isEmpty, !stem.isEmpty || kana.count(where: { !"ぁぃぅぇぉゃゅょゎ".contains($0) }) == 2
        else { return false }
        let matches = lookups?.words(kana, in: dictionary) ?? dictionary.words(kana)
        guard matches.hasLonger else { return false }
        if text.isEmpty { return true }
        let completed = reading(input + text)
        let next = lookups?.words(completed, in: dictionary) ?? dictionary.words(completed)
        return !next.words.isEmpty || (allowPrefix && next.hasLonger)
    }

    func previewNasalBoundary(in input: Substring, segments: ArraySlice<Segment>, before frozenEnd: Int,
                              lookups: inout Mozc.Lookups?, canHoldDoubledNasal: (ArraySlice<Segment>) -> Bool) -> Int? {
        guard let dictionary,
              input.utf8.contains(where: { $0 == UInt8(ascii: "n") || $0 == UInt8(ascii: "N") }) else { return nil }
        let raw = String(input)
        let keys = normalized(raw, characters: Array(raw))
        let frozenOffset = segments[..<frozenEnd].reduce(0) { $0 + $1.raw.count }
        let doubledOffsets = frozenOffset...(frozenOffset + 1)
        guard let lastNasal = keys.indices.dropFirst(2).dropLast().last(where: {
            keys[$0] == "n" && (keys[$0 - 1] != "n" || doubledOffsets.contains($0))
                && "aiueoy".contains(keys[$0 + 1])
        }) else { return nil }
        func words(_ reading: String) -> (words: [Word], hasLonger: Bool) {
            lookups?.words(reading, in: dictionary) ?? dictionary.words(reading)
        }
        func continuesWord(_ reading: String, at end: Int) -> Bool {
            hasWordContinuation(at: end, in: keys, startingWith: reading,
                                 allowPrefix: true, minimumSteps: 0, words: words)
        }
        func alreadySplit(at split: Int, from index: Int, offset: Int) -> Bool {
            var end = offset
            for part in segments[index...] {
                end += part.raw.count
                if end >= split { return end == split }
            }
            return false
        }
        var start = 0
        for index in segments.indices.prefix(upTo: frozenEnd) {
            defer { start += segments[index].raw.count }
            var kana = ""
            var end = start
            var previous = start
            var steps = 0
            while end <= lastNasal, end - start < 64 {
                let (part, length) = romaji.step(keys, at: end, final: true)
                if part.utf8.allSatisfy({ $0 < 128 }) { break }
                if steps >= 2, Self.isNasalBoundary(at: end, in: keys, part: part, length: length),
                   !words(kana + "ん").words.isEmpty, !alreadySplit(at: end + 1, from: index, offset: start),
                   hasWordContinuation(at: end + 1, in: keys, allowPrefix: true, words: words) {
                    return index
                }
                if doubledOffsets.contains(end), steps >= 2, end == previous + 1,
                   kana.hasSuffix("ん"), keys[previous] == "n", keys[end] == "n", length == 2,
                   let (syllable, vowel) = Self.nasalVowels[keys[end + 1]], part == syllable,
                   canHoldDoubledNasal(segments[index..<frozenEnd]),
                   continuesWord(kana + syllable, at: end + length)
                    || (romaji.step(keys, at: end + 1, final: true) == (vowel, 1)
                        && continuesWord(kana + vowel, at: end + length)) {
                    return index
                }
                kana += part
                previous = end
                end += length
                steps += 1
            }
        }
        return nil
    }

    private func keepsContractedGlide(after kana: String, in keys: [Character], at start: Int) -> Bool {
        let prefix = kana.suffix(64)
        guard prefix.count > 1 else { return false }
        let glide = romaji.step(keys, at: start, final: true).0
        if ["こんにゃ", "しんにゅ", "しんにょ"].contains(String(prefix.suffix(2)) + glide) { return true }

        func longestWord(_ stem: String, from offset: Int) -> (end: Int, cost: Int) {
            var reading = stem
            let first = stem.isEmpty ? "に" : stem
            let userLimit = first.decomposedStringWithCanonicalMapping.unicodeScalars.first.map {
                userScanLengths[$0, default: 0]
            } ?? 0
            var match = (end: 0, cost: Int.max)
            var i = offset
            var lookup = dictionary
            while i < keys.count, i - start < 64, lookup != nil || reading.count < userLimit {
                let (part, count) = romaji.step(keys, at: i, final: true)
                guard !part.utf8.allSatisfy({ $0 < 128 }) else { break }
                reading += part
                i += count
                if user[reading] != nil { return (keys.count + 1, Int.min) }
                if let matches = lookup?.words(reading) {
                    if let best = matches.words.min(by: { $0.cost < $1.cost }) { match = (i, best.cost) }
                    if !matches.hasLonger { lookup = nil }
                }
            }
            return match
        }

        var contracted = 0
        var separated = (end: 0, cost: Int.max)
        for index in prefix.indices.dropLast() {
            let stem = String(prefix[index...])
            contracted = max(contracted, longestWord(stem, from: start).end)
            let match = longestWord(stem, from: start + 1)
            if match.end > separated.end || (match.end == separated.end && match.cost < separated.cost) {
                separated = match
            }
        }
        if contracted > 0, contracted >= separated.end { return true }
        let standalone = longestWord("", from: start)
        return standalone.end > separated.end && standalone.cost <= separated.cost
    }

    private func japaneseReading(_ input: ArraySlice<Character>) -> String? {
        guard !input.contains(where: { $0.isUppercase || $0 == "_" }) else { return nil }
        let raw = Array(input)
        let kana = reading(raw, keys: normalized(String(input), characters: raw))
        return kana.contains(where: { $0.isASCII && $0.isLetter }) ? nil : kana
    }

    private func particleBody(_ input: ArraySlice<Character>,
                              particles: [String] = Self.japaneseParticles) -> Substring? {
        guard let kana = japaneseReading(input) else { return nil }
        return Self.particleBody(kana[...], particles: particles)
    }

    private static func particleBody(_ kana: Substring, particles: [String] = Self.japaneseParticles) -> Substring? {
        guard let particle = particles.first(where: { kana.hasPrefix($0) }) else { return nil }
        return kana.dropFirst(particle.count)
    }

    enum FileMatch { case preview, conversion, alternative }

    func fileRange(in input: String, mode: FileMatch) -> Range<Int>? {
        guard input.utf8.contains(UInt8(ascii: ".")) else { return nil }
        let raw = Array(input)
        guard raw.count <= Self.conversionLimit else { return nil }
        return path(in: raw, keys: normalized(input, characters: raw), firstSlash: raw.firstIndex(of: "/"),
                    mode: mode)
    }

    func previewIdentifier(in input: String, includingIncomplete: Bool = true) -> Range<Int>? {
        if input.utf8.contains(UInt8(ascii: "(")), let call = callIdentifier(in: Array(input)) {
            return call
        }
        return fileRange(in: input, mode: includingIncomplete ? .preview : .conversion)
    }

    private func callIdentifier(in raw: [Character]) -> Range<Int>? {
        guard raw.count <= Self.conversionLimit, let opening = raw.firstIndex(of: "("), opening > 0 else { return nil }
        func isCallName(_ name: ArraySlice<Character>) -> Bool {
            !name.isEmpty && name.allSatisfy(Self.isLiteralIdentifierKey)
                && name.split(separator: ".", omittingEmptySubsequences: false).allSatisfy {
                    $0.first.map { $0.isLetter || $0 == "_" } == true
                }
        }

        func isIdentifierTail(_ key: Character) -> Bool {
            key.isLetter || key.isNumber || key == "_"
        }

        func scanArguments(after opening: Int) -> (end: Int, closed: Bool, quoted: Bool, nestedCall: Bool, hasAccess: Bool)? {
            var end = opening + 1
            var depth = 1
            var quote: Character?
            var quoted = false
            var nestedCall = false
            var hasAccess = false
            var subscriptDepth = 0
            while end < raw.count, depth > 0 {
                let key = raw[end]
                if let delimiter = quote {
                    if key == "\\", end + 1 < raw.count {
                        end += 1
                    } else if key == delimiter {
                        quote = nil
                    }
                } else {
                    guard key.isASCII else { return nil }
                    switch key {
                    case "\"", "'":
                        if key == "'", raw[end - 1].isLetter { break }
                        quote = key
                        quoted = true
                    case "(":
                        depth += 1
                        nestedCall = nestedCall || isIdentifierTail(raw[end - 1])
                    case ")":
                        depth -= 1
                    case "[" where subscriptDepth > 0 || isIdentifierTail(raw[end - 1]):
                        subscriptDepth += 1
                    case "]" where subscriptDepth > 0:
                        subscriptDepth -= 1
                        hasAccess = hasAccess || subscriptDepth == 0
                    case "." where isIdentifierTail(raw[end - 1]) && end + 1 < raw.count:
                        let next = raw[end + 1]
                        hasAccess = hasAccess || next.isLetter || next == "_"
                    default:
                        break
                    }
                }
                end += 1
            }
            return (end, depth == 0, quoted, nestedCall, hasAccess)
        }

        let name = raw[..<opening]
        guard isCallName(name), let call = scanArguments(after: opening) else { return nil }
        var end = call.end
        while end < raw.count, raw[end] == "." {
            let member = raw[(end + 1)...].prefix(while: Self.isLiteralIdentifierKey)
            let next = member.endIndex
            guard next < raw.count, raw[next] == "(", isCallName(member),
                  let chained = scanArguments(after: next) else { break }
            end = chained.end
        }
        if end > call.end || call.nestedCall || (call.closed && end == opening + 2) { return 0..<end }

        let nameText = String(name)
        let arguments = raw[(opening + 1)..<(call.closed ? end - 1 : end)]
        if hasUserEntries {
            let nameKeys = Array(name)
            let mixedCase = zip(name, name.dropFirst()).contains { $0.isLowercase && $1.isUppercase }
            if let registered = registeredIdentifier(in: nameKeys, keys: normalized(nameText, characters: nameKeys),
                                                     mixedCase: mixedCase, inferredIdentifier: nil),
               registered.upperBound < opening, japaneseReading(arguments) != nil {
                return nil
            }
        }
        if call.hasAccess || name.contains(where: { ".-".contains($0) || $0.isNumber })
            || Self.englishWords[nameText]?.text == nameText { return 0..<end }
        guard let kana = japaneseReading(name) else { return 0..<end }
        let opaqueArguments = japaneseReading(arguments) == nil
        func isJapaneseWord(_ reading: String) -> Bool {
            if Self.japanese[reading] != nil || user[reading] != nil { return true }
            return dictionary?.words(reading).words.contains {
                !opaqueArguments || $0.text.kana(offset: -96) != reading
            } == true
        }
        guard !isJapaneseWord(kana), !Self.japaneseParticles.contains(where: {
            guard let particle = kana.firstRange(of: $0) else { return false }
            let stem = kana[..<particle.lowerBound]
            return stem.count >= 2 && isJapaneseWord(String(stem))
        }) else { return nil }
        guard call.quoted || opaqueArguments || arguments.contains(where: \.isNumber) else { return nil }
        return 0..<end
    }

    private func path(in raw: [Character], keys: [Character], firstSlash: Int?, mode: FileMatch = .conversion) -> Range<Int>? {
        let componentStart = (raw.lastIndex(of: "/") ?? -1) + 1
        let punctuationStart = raw.lastIndex(where: { !".,。、".contains($0) }).map { $0 + 1 } ?? 0
        let literalEnd = punctuationStart + raw[punctuationStart...].prefix(while: { ".,".contains($0) }).count
        let trailingPeriod = raw[punctuationStart...].contains(".")
        let directories = [
            "app", "bin", "build", "cache", "config", "desktop", "docs", "documents", "downloads", "etc", "home", "lib",
            "logs", "log", "opt", "src", "tests", "test", "tmp", "usr", "var",
        ]
        func isPathCharacter(_ character: Character) -> Bool {
            character.isASCII && (character.isLetter || character.isNumber || "-_.~/".contains(character))
        }
        func hasPathSuffix(after end: Int, minimumBody: Int = 0) -> Bool {
            guard let body = particleBody(raw[end...]) else { return false }
            let particleSplitsRomajiWord = firstSlash == nil && raw.first != "." && raw[end].isASCII
                && (body.first == "ん" || body.first == "っ")
            if particleSplitsRomajiWord { return false }
            var bodyCount = 0
            for character in body where !"ー。、！？!?「」".contains(character) {
                guard let scalar = character.unicodeScalars.first,
                      (0x3041...0x3096).contains(scalar.value) || scalar.properties.isIdeographic else { return false }
                bodyCount += 1
            }
            return bodyCount >= minimumBody
        }
        func pathRange(endingAt end: Int) -> Range<Int> {
            if end < raw.count, let firstSlash {
                for directory in directories where firstSlash > directory.count {
                    let start = firstSlash - directory.count
                    if raw[start..<firstSlash].elementsEqual(directory),
                       let prefix = japaneseReading(raw[..<start]),
                       Self.japaneseParticles.contains(where: { prefix.count >= $0.count + 2 && prefix.hasSuffix($0) }) {
                        return start..<end
                    }
                }
            }
            return 0..<end
        }

        if raw[componentStart...].first == ".", raw[..<componentStart].allSatisfy(isPathCharacter) {
            let dotfiles = [".env.example", ".env.local", ".env", ".gitignore", ".gitattributes", ".gitmodules",
                            ".gitconfig", ".editorconfig", ".dockerignore", ".npmrc", ".bashrc", ".zshrc", ".profile"]
            if let name = dotfiles.first(where: { raw[componentStart...].starts(with: $0) }) {
                let end = componentStart + name.count
                if end == punctuationStart { return 0..<literalEnd }
                if hasPathSuffix(after: end) { return pathRange(endingAt: end) }
                if raw[componentStart...].allSatisfy(isPathCharacter) { return 0..<raw.count }
            }
        }
        if let dot = raw[..<punctuationStart].lastIndex(of: "."), componentStart < dot, raw[..<dot].allSatisfy(isPathCharacter) {
            let suffix = raw[(dot + 1)...]
            if firstSlash == nil,
               let domain = ["com", "net", "org", "io", "dev", "jp"].first(where: { suffix.starts(with: $0) }),
               raw[..<dot].split(separator: ".", omittingEmptySubsequences: false).allSatisfy({ label in
                   !label.isEmpty && label.first != "-" && label.last != "-"
                       && label.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
               }),
               domain != "io" || mode == .alternative || japaneseReading(raw[..<dot]) == nil {
                let end = dot + 1 + domain.count
                if end == punctuationStart { return 0..<literalEnd }
                if hasPathSuffix(after: end),
                   romaji.step(keys, at: end - 1, final: true).0 != "っ" || japaneseReading(raw[..<dot]) == nil {
                    return pathRange(endingAt: end)
                }
            }

            // Match longer extensions before their prefixes so only the suffix is read as Japanese.
            let extensions = ["swiftinterface", "swiftmodule", "swiftdoc", "jsonnet", "config", "jsonl", "swift",
                              "toml", "yaml", "json", "html", "jpeg", "lock", "txt", "yml", "css", "csv", "tsv",
                              "docx", "pdf", "png", "jpg", "cpp", "tsx", "jsx", "log", "env", "sql", "xml",
                              "java", "php", "zip", "vue", "exe", "bak", "doc", "iso", "out", "md", "rb",
                              "py", "js", "ts", "rs", "go", "sh", "gz", "in", "so", "c", "h"]
            if let ext = extensions.first(where: { suffix.starts(with: $0) }) {
                let end = dot + 1 + ext.count
                if ext == "java", firstSlash == nil, mode != .alternative, japaneseReading(raw[..<dot]) != nil { return nil }
                if end == punctuationStart { return 0..<literalEnd }
                if ["in", "iso", "so"].contains(ext), firstSlash == nil, raw[end].isASCII,
                   raw[..<dot].allSatisfy(\.isLetter), Self.englishWords[String(keys[..<dot])] == nil {
                    let stem = raw[..<dot]
                    if stem.dropFirst().allSatisfy(\.isLowercase), japaneseReading(keys[..<dot]) != nil { return nil }
                    for start in stem.indices where stem[start].isUppercase {
                        if Self.identifierWords[stem[start], default: []].contains(where: { name in
                            Self.productIdentifiers[name] != nil && stem[start...].starts(with: name)
                                && Self.hasProductSuffix(stem[(start + name.count)...])
                        }) { return nil }
                    }
                }
                let splitsMora: Bool
                if ext.count == 1, firstSlash == nil {
                    let (mora, length) = romaji.step(keys, at: dot + 1, final: true)
                    let stem = raw[..<dot]
                    let basename = String(stem)
                    var followsHeader = ext == "h" && length > 1 && raw[end...].starts(with: "wo")
                        && (Self.englishWords[basename]?.text == basename || japaneseReading(stem) == nil)
                    if followsHeader, let dictionary {
                        followsHeader = !hasWordContinuation(at: dot + 1 + length, in: keys, startingWith: mora,
                                                             minimumSteps: 1, words: dictionary.words)
                    }
                    splitsMora = (length > 1 && !followsHeader) || (mora == "っ" && japaneseReading(stem) != nil)
                } else {
                    splitsMora = false
                }
                let ambiguousExtension = trailingPeriod && firstSlash == nil && raw[end].isASCII
                    && japaneseReading(suffix.prefix(ext.count)) != nil && japaneseReading(raw[..<dot]) != nil
                if (!splitsMora && !ambiguousExtension && hasPathSuffix(after: end))
                    || (mode == .preview && ext.count > 1 && !trailingPeriod && raw[end...].allSatisfy(isPathCharacter)) {
                    return pathRange(endingAt: end)
                }
            }
            if mode == .preview, !suffix.isEmpty, extensions.contains(where: { $0.starts(with: suffix) }) {
                return pathRange(endingAt: raw.count)
            }
        }
        if firstSlash != nil, !raw[componentStart...].contains("."),
           raw[..<componentStart].allSatisfy(isPathCharacter) {
            for end in raw.indices.dropFirst(componentStart + 1) {
                let previous = raw[end - 1]
                guard isPathCharacter(previous) else { break }
                let romajiSuffix = raw[end].isASCII
                guard previous.isLetter else { continue }
                let (first, _) = romaji.step(keys, at: end, final: true)
                guard Self.japaneseParticles.contains(where: { $0.hasPrefix(first) }) else { continue }
                let component = raw[componentStart..<end]
                let needsLongerSuffix = romajiSuffix && !directories.contains(String(component).lowercased())
                if hasPathSuffix(after: end, minimumBody: needsLongerSuffix ? 4 : 0),
                   !needsLongerSuffix || japaneseReading(component) == nil {
                    return pathRange(endingAt: end)
                }
            }
        }
        return nil
    }

    private func shortcutIdentifier(in raw: [Character], keys: [Character]) -> Range<Int>? {
        guard keys.first == "z", (2...Self.conversionLimit).contains(keys.count),
              romaji.startsWithSymbolShortcut(keys) else { return nil }
        let uppercase = raw[0] != keys[0] || raw[1] != keys[1]
        if raw.count == 2 { return uppercase ? 0..<2 : nil }
        guard "hjkl-".contains(keys[1]), !raw.contains(where: { "/@\\:".contains($0) }) else { return nil }
        let firstSplit = raw[0].isUppercase && raw[1].isUppercase && !raw.contains("(")
            && (!raw.contains(".") || path(in: raw, keys: keys, firstSlash: nil, mode: .preview) == nil) ? 2 : 3
        let end = raw.prefix(while: Self.isLiteralIdentifierKey).count
        guard end >= firstSplit, uppercase || raw[2..<end].contains(where: { $0.isUppercase || $0 == "_" })
                || reading(raw, keys: keys, startingAt: 2).contains(where: { $0.isASCII && $0.isLetter }) else { return nil }
        if hasUserEntries, user[String(keys)] != nil { return 0..<raw.count }
        for split in firstSplit..<min(raw.count, end + 1) {
            let (next, _) = romaji.step(keys, at: split, final: true)
            if Self.japaneseParticles.contains(where: { $0.hasPrefix(next) }),
               let body = particleBody(raw[split...]), body.first?.isASCII == false {
                return 0..<split
            }
        }
        return end > 2 ? 0..<end : nil
    }

    private static func isLiteralIdentifierKey(_ key: Character) -> Bool {
        key.isASCII && (key.isLetter || key.isNumber || "._-".contains(key))
    }

    func startsWithRegisteredIdentifier(_ input: String) -> Bool {
        guard !input.utf8.allSatisfy({ (97...122).contains($0) }) else { return false }
        let raw = Array(input)
        let mixedCase = zip(raw, raw.dropFirst()).contains { $0.isLowercase && $1.isUppercase }
        return registeredIdentifier(in: raw, keys: normalized(input, characters: raw), mixedCase: mixedCase,
                                    inferredIdentifier: nil, preview: true) != nil
    }

    private func registeredIdentifier(in raw: [Character], keys: [Character], mixedCase: Bool,
                                      inferredIdentifier: Range<Int>?, preview: Bool = false) -> Range<Int>? {
        guard let first = keys.first?.asciiValue else { return nil }
        let limit = min(32, userScanLengths[Unicode.Scalar(first), default: 0])
        guard limit > 0, preview || !raw.contains(where: { "/@\\:".contains($0) }) else { return nil }
        let splitsInput = (inferredIdentifier?.count ?? raw.count) < raw.count
        let filenameEnd = inferredIdentifier.flatMap { raw[$0].contains(".") ? $0.upperBound : nil } ?? 0
        var hasLetter = false
        var hasMarker = mixedCase
        var match: Range<Int>?
        for i in keys.indices.prefix(limit) {
            let key = keys[i]
            guard Self.isLiteralIdentifierKey(key) else { break }
            hasLetter = hasLetter || key.isLetter
            hasMarker = hasMarker || !key.isLetter
            let end = i + 1
            let exact = end == raw.count
            guard hasLetter, hasMarker || (exact && splitsInput), user[String(keys[...i])] != nil else { continue }
            if exact || preview { return 0..<end }
            guard end >= filenameEnd else { continue }
            if let body = particleBody(raw[end...]),
               !raw[end].isASCII || (body.count >= 2 && body.first?.isASCII == false) {
                match = 0..<end
            }
        }
        return match
    }

    static func clockQualifier(_ suffix: Substring) -> (text: String, tail: Substring)? {
        let text: String
        switch suffix.prefix(2) {
        case "ごろ": text = "ごろ"
        case "まえ": text = "前"
        case "すぎ": text = "過ぎ"
        default: return nil
        }
        let tail = suffix.dropFirst(2)
        if !tail.allSatisfy({ "。、！？!?".contains($0) }) {
            guard let body = particleBody(tail, particles: ["に", "から", "まで"]),
                  body.first != "ー", body.first != "ん", body.first != "っ" else { return nil }
        }
        return (text, tail)
    }

    private func clockPrefix(_ input: String, raw: [Character], keys: [Character]) -> (range: Range<Int>, text: String)? {
        guard let time = Self.numericTime(input) else { return nil }
        let inputTail = raw[time.end...]
        guard !inputTail.isEmpty, !inputTail.dropLast().contains("."), let kana = japaneseReading(inputTail) else { return nil }
        let qualifier = Self.clockQualifier(kana[...])
        let tail = qualifier?.tail ?? kana[...]
        guard let end = consumeKana(kana[..<tail.startIndex], in: keys, at: time.end) else { return nil }
        let clock = (0..<end, String(raw[..<time.end]) + (qualifier?.text ?? ""))
        if qualifier != nil, tail.allSatisfy(\.isPunctuation) { return clock }
        guard let body = Self.particleBody(tail),
              body.allSatisfy({ !$0.isASCII || "!?".contains($0) }) else { return nil }
        let suffix = raw[end...]
        if suffix.first?.isASCII == true {
            let continuation = body.prefix(while: \.isLetter)
            guard body.first != "ん", body.first != "っ",
                  !(suffix.starts(with: "mo") && Self.isParticle(String(continuation))) else { return nil }
            if continuation.count > 1 {
                let word = String(suffix).trimmingCharacters(in: .punctuationCharacters)
                if word == "noon" || Self.isPreviewEnglishWord(word[...]) { return nil }
            }
        }
        return clock
    }

    private func identifier(in raw: [Character], keys: [Character], mixedCase: Bool) -> Range<Int>? {
        guard !raw.contains(where: { "@\\:".contains($0) }) else { return nil }
        let particles = Self.japaneseParticles
        let firstSlash = raw.firstIndex(of: "/")
        if let firstSlash, raw.starts(with: "//") || (raw.first != "." && raw[..<firstSlash].contains(".")) {
            return nil
        }
        if firstSlash != nil || raw.contains(".") {
            if let range = path(in: raw, keys: keys, firstSlash: firstSlash) { return range }
            if firstSlash != nil { return nil }
        }

        for start in raw.indices where raw[start].isASCII && (raw[start].isUppercase || mixedCase) {
            guard start == 0 || !raw[start - 1].isUppercase else { continue }
            var ends: [Int] = []
            var end = start
            while end < raw.count, raw[end].isASCII,
                  raw[end].isUppercase || raw[end].isNumber || raw[end] == "_" {
                end += 1
            }
            if end - start >= 2, raw[end - 1] != "_" {
                ends.append(end)
                if end < raw.count, raw[end] == "." {
                    end += 1
                    let extensionStart = end
                    while end < min(raw.count, extensionStart + 5), raw[end].isASCII,
                          raw[end].isLowercase || raw[end].isNumber {
                        end += 1
                        ends.append(end)
                    }
                }
            }
            for word in Self.identifierWords[raw[start], default: []] where raw[start...].starts(with: word) {
                let end = start + word.count
                if Self.productIdentifiers[word] != nil, !Self.hasProductSuffix(raw[end...]) { continue }
                if Self.englishWords[word.lowercased()]?.text != word {
                    guard end < raw.count else { continue }
                    if start > 0 {
                        guard let prefix = japaneseReading(raw[..<start]),
                              prefix.hasSuffix("は") || prefix.hasSuffix("を") else { continue }
                    }
                }
                ends.append(end)
            }
            guard !ends.isEmpty, let prefix = japaneseReading(raw[..<start]) else { continue }
            for end in ends.sorted(by: >) {
                guard let suffix = japaneseReading(raw[end...]) else { continue }
                if particles.contains(where: { suffix.hasPrefix($0) && suffix.count > $0.count })
                    || (suffix.isEmpty && prefix.count >= 3 && particles.contains(where: { prefix.hasSuffix($0) }))
                    || (start == 0 && end == raw.count && raw[start..<end].contains(".")) {
                    return start..<end
                }
            }
        }
        if let marker = raw.lastIndex(where: { $0 == "_" || ($0.isASCII && $0.isUppercase) }), marker > 0,
           raw[marker] == "_" || raw[0].isLowercase,
           raw[..<marker].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }) {
            var fallbackEnd: Int?
            for end in raw[(marker + 1)...].dropFirst(raw[marker] == "_" ? 1 : 0).indices {
                guard raw[end - 1].isASCII, raw[end - 1].isLetter || raw[end - 1].isNumber else { break }
                let (first, _) = romaji.step(keys, at: end, final: true)
                guard particles.contains(where: { $0.hasPrefix(first) }),
                      let suffix = japaneseReading(raw[end...]),
                      let particle = particles.first(where: { suffix.hasPrefix($0) }) else { continue }
                let body = suffix.dropFirst(particle.count).trimmingCharacters(in: .punctuationCharacters)
                guard let head = body.first, head != "を", head != "ん" else { continue }
                if head.unicodeScalars.first?.properties.isIdeographic == true { return 0..<end }
                let startsWithParticle = particles.contains(where: { body.hasPrefix($0) })
                var word = ""
                for (offset, character) in body.prefix(64).enumerated() {
                    word.append(character)
                    let matches = dictionary?.words(word)
                    if offset > 0,
                       Self.japanese[word] != nil || user[word] != nil || matches?.words.isEmpty == false {
                        if !startsWithParticle || particle == "を" { return 0..<end }
                        if fallbackEnd == nil { fallbackEnd = end }
                        break
                    }
                    if matches?.hasLonger == false && user.isEmpty && dictionary?.hasConnections == true { break }
                }
            }
            if let fallbackEnd { return 0..<fallbackEnd }
        }
        return nil
    }

    private static func previousSentenceTopics(in context: String) -> Set<Substring> {
        guard !context.isEmpty else { return [] }

        let terminators = "。！？!?"
        func terminates(_ character: Character) -> Bool {
            terminators.contains(character)
        }

        func isKanji(_ character: Character) -> Bool {
            character == "々" || character.unicodeScalars.first?.properties.isIdeographic == true
        }

        let utf16 = context.utf16
        let expectsNoun = context.hasSuffix("の")
        let continuationLimit = expectsNoun ? 16 : 8
        // Each terminator has a single UTF-16 unit and no alternate canonical form.
        guard utf16.reversed().prefix(continuationLimit + 1).contains(where: terminators.utf16.contains) else { return [] }

        var start = context.endIndex
        var length = 0
        while start != context.startIndex {
            let previous = context.index(before: start)
            length += utf16.distance(from: previous, to: start)
            if length > 48 { break }
            start = previous
        }

        let window = context[start...]
        let line = window.lastIndex(where: \.isNewline).map { window[window.index(after: $0)...] } ?? window
        guard let end = line.lastIndex(where: terminates) else { return [] }
        let continuation = line[line.index(after: end)...]
        guard continuation.utf16.count <= continuationLimit else { return [] }
        var sentence = line[..<end]
        while let last = sentence.last, terminates(last) { sentence = sentence.dropLast() }
        if let boundary = sentence.lastIndex(where: terminates) {
            sentence = sentence[sentence.index(after: boundary)...]
        }
        // The input controller may already have clipped the run at the window boundary.
        if sentence.startIndex == start,
           start == context.startIndex ? length == 48 : isKanji(context[context.index(before: start)]) {
            if start == context.startIndex, let first = sentence.first?.unicodeScalars.first,
               first.value == 0xFFFD || first.properties.isVariationSelector {
                sentence = sentence.dropFirst()
            }
            sentence = sentence.drop(while: isKanji)
        }
        let runs = sentence.split(whereSeparator: { !isKanji($0) })
        var topics = Set(runs.filter { $0.count >= 2 })
        if expectsNoun,
           let partitive = ["このうち", "そのうち", "これらのうち", "それらのうち"].first(where: continuation.hasPrefix),
           continuation.dropFirst(partitive.count).first?.isNumber == true {
            topics.formUnion(runs.lazy.filter { $0.count >= 4 }.map { $0.suffix(2) })
        }
        return topics
    }

    struct ConnectionCosts {
        let matrix: UnsafeRawBufferPointer
        let width: Int

        func connection(_ right: Int, _ left: Int) -> Int {
            guard UInt(bitPattern: right) < width, UInt(bitPattern: left) < width else { return 0 }
            let bytes = matrix.loadUnaligned(fromByteOffset: 4 * (right * width + left), as: Int32.self)
            return Int(Int32(littleEndian: bytes))
        }

        func standalone(_ word: Word) -> Int {
            connection(0, word.left) + word.cost + connection(word.right, 0)
        }
    }

    private func compoundPreference(_ kana: String, words: [Word], after end: Int, in keys: [Character],
                                   context: String, dictionary: Mozc, lookups: inout Mozc.Lookups?) -> (text: String, bonus: Int)? {
        func isPair(_ text: String) -> Bool {
            text.utf8.count <= 8 && text.unicodeScalars.count == 2 && text.unicodeScalars.allSatisfy(\.properties.isIdeographic)
        }
        guard words.count > 1, (6...24).contains(kana.utf8.count) else { return nil }
        let tail = context.unicodeScalars.suffix(2)
        guard tail.count == 2, tail.allSatisfy(\.properties.isIdeographic),
              kana.unicodeScalars.allSatisfy({ (0x3041...0x3096).contains($0.value) }),
              compoundBoundary(after: end, in: keys),
              let start = tail.startIndex.samePosition(in: context),
              words.contains(where: { isPair($0.text) }),
              words.dropFirst().contains(where: { $0.text != words[0].text }) else { return nil }
        let prefix = String(context[start...])
        let key = prefix + kana
        let compounds = lookups?.words(key, in: dictionary) ?? dictionary.words(key)
        var match: String?
        for compound in compounds.words where compound.text.utf8.count <= 16 && compound.text.utf8.starts(with: prefix.utf8) {
            let suffix = String(compound.text.unicodeScalars.dropFirst(2))
            guard isPair(suffix), words.contains(where: { $0.text.utf8.elementsEqual(suffix.utf8) }) else { continue }
            if let match, match != suffix { return nil }
            match = suffix
        }
        guard let match else { return nil }
        return dictionary.withConnectionMatrix { matrix, width in
            let costs = ConnectionCosts(matrix: matrix, width: width)
            func cost(_ rows: [Word], _ text: String) -> Int? {
                rows.lazy.filter { $0.text.utf8.elementsEqual(text.utf8) }.map(costs.standalone).min()
            }
            guard let continuation = cost(compounds.words, prefix + match),
                  let best = words.lazy.map(costs.standalone).min(), continuation <= best,
                  let target = cost(words, match) else { return nil }
            let maximumBonus = 3600
            let bonus = min(maximumBonus, target - best + 500)
            guard bonus < maximumBonus, consumeKana("だった", in: keys, at: end) != nil else { return (match, bonus) }

            func written(_ reading: String) -> [Word] {
                let rows = lookups?.words(reading, in: dictionary) ?? dictionary.words(reading)
                return rows.words.filter { $0.text == reading }
            }
            // shortcut: score the だった prefix, revisit if longer copulas need a different connection.
            let tails = written("た")
            var endings = written("だった").map { (left: $0.left, cost: $0.cost + costs.connection($0.right, 0)) }
            for stem in written("だっ") {
                let rest = tails.lazy.map { costs.connection(stem.right, $0.left) + $0.cost + costs.connection($0.right, 0) }.min()
                if let rest { endings.append((stem.left, stem.cost + rest)) }
            }
            guard !endings.isEmpty else { return (match, bonus) }

            func attached(_ word: Word) -> Int {
                let rest = endings.reduce(Int.max) { min($0, costs.connection(word.right, $1.left) + $1.cost) }
                return costs.connection(0, word.left) + word.cost + rest
            }
            guard let bestAttached = words.lazy.map(attached).min(),
                  let targetAttached = words.lazy.filter({ $0.text == match }).map(attached).min() else { return (match, bonus) }
            return (match, min(maximumBonus, max(bonus, targetAttached - bestAttached + 1)))
        }
    }

    private func compoundBoundary(after end: Int, in keys: [Character]) -> Bool {
        if end == keys.count { return true }
        let punctuation = "。！？、!?"
        let (next, length) = romaji.step(keys, at: end, final: true)
        if "はがをにでのともへ".contains(next) || punctuation.contains(next) { return true }
        if keys.count - end <= 3, keys[end...].allSatisfy(\.isASCII),
           romaji.prefixes.contains(String(keys[end...])) { return true }

        let tails: [Substring] = switch next {
        case "だ": ["", "が", "から", "け", "けど", "し", "った", "ったら", "と", "ね", "よ", "ろ", "ろう"]
        case "か": ["ら"]
        case "ま": ["で"]
        case "な": ["ら", "らば"]
        default: []
        }
        return tails.contains { tail in
            guard let following = consumeKana(tail, in: keys, at: end + length) else { return false }
            if following == keys.count { return true }
            let (particle, _) = romaji.step(keys, at: following, final: true)
            return punctuation.contains(particle) || (tail == "った" && (particle == "か" || particle == "の"))
        }
    }

    private static let pastNarrativePrefix = "きのうは"

    func hasPastNarrativePrefix(_ word: Segment, following: Segment) -> Bool {
        dictionary != nil && (word.text == "機能" || word.text == "昨日")
            && reading(word.raw + following.raw).hasPrefix(Self.pastNarrativePrefix)
    }

    private static func hasPastNarrative(_ kana: String) -> Bool {
        guard kana.hasPrefix(pastNarrativePrefix) else { return false }
        var clause = kana.dropFirst(pastNarrativePrefix.count).prefix { !"。！？!?".contains($0) }
        while clause.last == "、" { clause = clause.dropLast() }
        let ending = ["ました", "でした", "だった", "かった"].first { clause.hasSuffix($0) }
        guard ending != nil || clause.hasSuffix("た") || clause.hasSuffix("んだ") || clause.hasSuffix("いだ") else { return false }
        let predicate = clause.dropLast(ending?.count ?? 1)
        if ending == "かった", predicate.count >= 2, !predicate.hasSuffix("な") { return true }
        if ending == "ました", predicate.hasSuffix("あい") { return true }
        if ending == "でした" || ending == "だった",
           predicate.hasSuffix("やすみ") || ["はれ", "あめ", "くもり", "ゆき"].contains(predicate) { return true }

        for index in predicate.indices.dropFirst(2) {
            let tail = predicate[index...]
            if ending == nil && tail == "にいっ" || ending == "ました" && tail == "にいき" { return true }
            let particleLength: Int
            if tail.hasPrefix("から") {
                particleLength = 2
            } else if "をとへがで".contains(predicate[index]) {
                particleLength = 1
            } else {
                continue
            }
            let following = tail.dropFirst(particleLength)
            if following.count >= 2, following.first != "ん" { return true }
        }
        return false
    }

    fileprivate enum Cue: Sendable {
        case publication, measurement, weather, cause, programmingLanguage, crossing, meal, choice, appointment

        func preferredVerb(_ reading: String) -> (text: String, bonus: Int)? {
            switch self {
            case .appointment where reading == "あう": ("会う", 1600)
            case .publication where reading.hasPrefix("のせ"): ("載せ" + reading.dropFirst(2), 200)
            case .measurement where reading.hasPrefix("はか"): ("測" + reading.dropFirst(2), 700)
            case .weather where reading.hasPrefix("ふ"): ("降" + reading.dropFirst(), 850)
            case .crossing where reading.hasPrefix("わた") && reading.dropFirst(2).first.map({ "らりるれろっ".contains($0) }) == true:
                ("渡" + reading.dropFirst(2), 500)
            default: nil
            }
        }
    }

    private func consumeKana(_ prefix: Substring, in keys: [Character], at start: Int) -> Int? {
        var remaining = prefix
        var index = start
        while index < keys.count, !remaining.isEmpty {
            let (part, length) = romaji.step(keys, at: index, final: true)
            guard remaining.hasPrefix(part) else { return nil }
            remaining = remaining.dropFirst(part.count)
            index += length
        }
        return remaining.isEmpty ? index : nil
    }

    private func consumeModifier(in keys: [Character], at start: Int) -> Int? {
        var modifier = ""
        var index = start
        var end: Int?
        while index < keys.count {
            let (part, length) = romaji.step(keys, at: index, final: true)
            modifier += part
            guard Usage.modifierPrefixes.contains(modifier) else { break }
            index += length
            if Usage.modifiers.contains(modifier) { end = index }
        }
        return end
    }

    private func preferredUsage(_ kana: String, in keys: [Character], from start: Int, to end: Int,
                                context: String, writingMedium: Bool, rules: LexicalRules) -> (text: String, bonus: Int)? {
        if start == 0, end < keys.count, let number = rules.hourNumber,
           consumeKana("じかん", in: keys, at: end) != nil {
            return (number, 5000)
        }
        guard let choices = rules.choices else { return nil }
        if kana == "かい" {
            guard end < keys.count, "たて".contains(romaji.step(keys, at: end, final: true).0) else { return nil }
        }
        let prefixLimit = 24
        let prefix: String?
        if (start > 0 || !context.isEmpty), choices.contains(where: { !$0.left.isEmpty }) {
            let prefixKeys = Array(keys[..<start].suffix(prefixLimit))
            prefix = reading(prefixKeys, keys: prefixKeys)
        } else {
            prefix = nil
        }
        let preceding = prefix.map {
            !context.isEmpty && start <= prefixLimit && $0.count < 8 ? String(context.suffix(8)) + $0 : $0
        } ?? ""
        func atBoundary(_ index: Int) -> Bool {
            index == keys.count || "、。！？,.!?".contains(keys[index])
        }
        var firstStep: (String, Int)?
        func followingStep() -> (String, Int) {
            if let firstStep { return firstStep }
            let step = romaji.step(keys, at: end, final: true)
            firstStep = step
            return step
        }
        func match(before: String?, after: Int?) -> (text: String, bonus: Int)? {
            for choice in choices {
                let followsLeftClue = choice.follows(preceding) || before.map(choice.follows) == true
                let followsMedium = writingMedium && choice.afterWritingMedium
                let follows = followsLeftClue || followsMedium
                let bonus = followsMedium && !followsLeftClue ? 650 : 3600
                if choice.requireBoth && !follows { continue }
                if follows && !choice.requireBoth && (!choice.atPhraseEnd || atBoundary(end)) {
                    return (choice.text, bonus)
                }
                guard end < keys.count, !choice.right.isEmpty else { continue }
                let (part, length) = followingStep()
                guard let first = part.first, let clues = choice.right[first] else { continue }
                for clue in clues {
                    if clue[...].hasPrefix(part),
                       let next = consumeKana(clue.dropFirst(part.count), in: keys, at: end + length),
                       !choice.atPhraseEnd || atBoundary(next) {
                        return (choice.text, bonus)
                    }
                    if let after, clue.count > 1,
                       let next = consumeKana(clue.dropFirst(), in: keys, at: after),
                       !choice.atPhraseEnd || atBoundary(next) {
                        return (choice.text, bonus)
                    }
                }
            }
            return nil
        }
        if let direct = match(before: nil, after: nil) { return direct }
        let beforeModifier = prefix.flatMap {
            Usage.beforeModifier(start <= prefixLimit ? context + $0 : $0).map(String.init)
        }
        var afterModifier: Int?
        if end < keys.count, choices.contains(where: { !$0.right.isEmpty }) {
            let (particle, length) = followingStep()
            if particle.count == 1, let first = particle.first, Usage.modifierParticles.contains(first),
               let next = consumeModifier(in: keys, at: end + length), next < keys.count,
               consumeModifier(in: keys, at: next) == nil {
                afterModifier = next
            }
        }
        guard beforeModifier != nil || afterModifier != nil else { return nil }
        return match(before: beforeModifier, after: afterModifier)
    }

    fileprivate enum EverydayReading: String, CaseIterable, Sendable {
        case choice = "しよ"
        case corner = "かど"
        case tooth = "は"
    }

    private func everydayPreference(for reading: EverydayReading?, after end: Int, in keys: [Character], cue: Cue?) -> (text: String, bonus: Int)? {
        guard let reading, end < keys.count else { return nil }
        switch reading {
        case .choice where cue == .choice || cue == .appointment:
            guard var following = consumeKana("う", in: keys, at: end) else { return nil }
            if following < keys.count {
                let (particle, length) = romaji.step(keys, at: following, final: true)
                if "かねよ".contains(particle) { following += length }
            }
            if following == keys.count || "。！？!?、」".contains(romaji.step(keys, at: following, final: true).0) {
                return (reading.rawValue, 650)
            }
        case .corner:
            let (particle, length) = romaji.step(keys, at: end, final: true)
            guard particle == "を" || particle == "で" else { return nil }
            let following = end + length
            let turn = consumeKana("みぎに", in: keys, at: following)
                ?? consumeKana("ひだりに", in: keys, at: following) ?? following
            if let stem = consumeKana("まが", in: keys, at: turn), stem < keys.count,
               "らりるれろっ".contains(romaji.step(keys, at: stem, final: true).0) {
                return ("角", 450)
            }
        case .tooth:
            if let following = consumeKana("がいた", in: keys, at: end), following < keys.count,
               "いかくけ".contains(romaji.step(keys, at: following, final: true).0) {
                return ("歯", 550)
            }
        case .choice: break
        }
        return nil
    }

    private static let programmingLanguages: Set<String> = [
        "Swift", "Ruby", "Python", "JavaScript", "TypeScript", "Rust", "Kotlin", "Java", "Scala", "Clojure",
        "Elixir", "Erlang", "Haskell", "Perl", "PHP", "Zig", "Go", "SQL",
    ]
    private static let writingMedia = programmingLanguages.union(["Markdown", "HTML", "CSS"])

    private static func committedTechnicalTerm(in context: String) -> (name: String, particle: Character)? {
        guard let particle = context.last, particle == "で" || particle == "の" else { return nil }
        let name = context.dropLast().reversed().prefix {
            $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_")
        }
        return (String(name.reversed()), particle)
    }

    private func programmingNounBoundary(_ keys: [Character], after end: Int) -> Bool {
        if end == keys.count { return true }
        let (next, length) = romaji.step(keys, at: end, final: true)
        if "。！？!?、」".contains(next) { return true }
        guard next == "を" else { return false }
        let following = end + length
        return following == keys.count || romaji.step(keys, at: following, final: true).0.first?.isASCII == false
    }

    private static let nounCues: [String: (noun: String, particle: String, cue: Cue)] = [
        "れい": ("例", "を", .publication),
        "きじ": ("記事", "を", .publication),
        "しゃしん": ("写真", "を", .publication),
        "がぞう": ("画像", "を", .publication),
        "しようりょう": ("使用量", "を", .measurement),
        "おんど": ("温度", "を", .measurement),
        "きょり": ("距離", "を", .measurement),
        "しんちょう": ("身長", "を", .measurement),
        "そくど": ("速度", "を", .measurement),
        "ながさ": ("長さ", "を", .measurement),
        "ふかさ": ("深さ", "を", .measurement),
        "あめ": ("雨", "が", .weather),
        "ゆき": ("雪", "が", .weather),
        "ふぐあい": ("不具合", "の", .cause),
        "じこ": ("事故", "の", .cause),
        "こしょう": ("故障", "の", .cause),
        "えらー": ("エラー", "の", .cause),
        "しょうがい": ("障害", "の", .cause),
        "はし": ("橋", "を", .crossing),
        "おうだんほどう": ("横断歩道", "を", .crossing),
        "どうろ": ("道路", "を", .crossing),
        "こうさてん": ("交差点", "を", .crossing),
        "なに": ("何", "に", .choice),
        "どれ": ("どれ", "に", .choice),
        "どちら": ("どちら", "に", .choice),
        "どっち": ("どっち", "に", .choice),
        "おひる": ("お昼", "は", .meal),
        "あさごはん": ("朝ごはん", "は", .meal),
        "ごはん": ("ご飯", "は", .meal),
        "ばんごはん": ("晩ごはん", "は", .meal),
        "ゆうはん": ("夕飯", "は", .meal),
        "ちょうしょく": ("朝食", "は", .meal),
        "ちゅうしょく": ("昼食", "は", .meal),
        "ゆうしょく": ("夕食", "は", .meal),
    ]

    private static let writtenCauseCues = nounCues.values.compactMap { entry in
        entry.cue == .cause ? entry.noun + entry.particle : nil
    }

    fileprivate final class LexicalRules: Sendable {
        let choices: [Usage]?
        let nounCue: (noun: String, particle: String, cue: Cue)?
        let hourNumber: String?
        let everyday: EverydayReading?

        init(choices: [Usage]?, nounCue: (noun: String, particle: String, cue: Cue)? = nil,
             hourNumber: String? = nil, everyday: EverydayReading? = nil) {
            self.choices = choices
            self.nounCue = nounCue
            self.hourNumber = hourNumber
            self.everyday = everyday
        }
    }

    fileprivate static let lexicalRules: [String: LexicalRules] = {
        var rules = Usage.byReading.mapValues { LexicalRules(choices: $0) }
        let extraReadings = Set(nounCues.keys).union(Usage.hourNumbers.keys)
            .union(EverydayReading.allCases.map(\.rawValue))
        for reading in extraReadings {
            rules[reading] = LexicalRules(choices: Usage.byReading[reading], nounCue: nounCues[reading],
                                          hourNumber: Usage.hourNumbers[reading], everyday: EverydayReading(rawValue: reading))
        }
        return rules
    }()

    private static func followsWrittenCauseCue(_ context: String) -> Bool {
        writtenCauseCues.contains { cue in
            guard context.hasSuffix(cue) else { return false }
            guard let previous = context.dropLast(cue.count).last?.unicodeScalars.first else { return true }
            // shortcut: exclude attached words of the same script, revisit with written word boundaries.
            if cue.unicodeScalars.first?.properties.isIdeographic == true {
                return !previous.properties.isIdeographic && previous != "々"
            }
            return !(0x30A0...0x30FF).contains(previous.value)
        }
    }

    private func edges(_ input: String, context: String, reachableOnly: Bool = false,
                       lookups: inout Mozc.Lookups?) -> ([Character], [[Edge]]) {
        let raw = Array(input)
        let bytes = input.utf8
        let lowercaseLetters = bytes.allSatisfy { (97...122).contains($0) }
        let keys = lowercaseLetters ? raw : normalized(input, characters: raw)
        var graph = [[Edge]](repeating: [], count: raw.count)
        guard !raw.isEmpty else { return (raw, graph) }
        let n = raw.count
        let bias = min(max(-5000, englishBias), 5000)
        let mixedCase = !lowercaseLetters && zip(raw, raw.dropFirst()).contains { $0.isLowercase && $1.isUppercase }
        let shortcutIdentifier = shortcutIdentifier(in: raw, keys: keys)
        let callIdentifier = !lowercaseLetters && bytes.contains(UInt8(ascii: "(")) ? self.callIdentifier(in: raw) : nil
        let inferredIdentifier = callIdentifier ?? shortcutIdentifier
            ?? (lowercaseLetters || n > Self.conversionLimit ? nil : self.identifier(in: raw, keys: keys, mixedCase: mixedCase))
        let registeredIdentifier = hasUserEntries && !lowercaseLetters && callIdentifier == nil && n <= Self.conversionLimit
            ? registeredIdentifier(in: raw, keys: keys, mixedCase: mixedCase,
                                   inferredIdentifier: inferredIdentifier) : nil
        let clock = lowercaseLetters || n > Self.conversionLimit ? nil : clockPrefix(input, raw: raw, keys: keys)
        let identifier = registeredIdentifier ?? inferredIdentifier ?? clock?.range
        let isoDate = n == 10 && raw[4] == "-" && input.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}/) != nil
        let uppercasePunctuation = n == 2 && raw[0] == "Z" && ".,".contains(raw[1])
        let symbolSlash = input == "z/" && hasRomajiPair("z", "/")
        let literal = mixedCase || isoDate || uppercasePunctuation
            || (!lowercaseLetters && !symbolSlash && input.contains { "_/@\\:".contains($0) })
        var sentenceProducts = identifier == nil && mixedCase && n <= Self.conversionLimit
            ? consecutiveProductIdentifiers(in: raw)[...] : []
        let hasIdentifier = identifier != nil || !sentenceProducts.isEmpty
        if (literal && !hasIdentifier) || n > Self.conversionLimit {
            graph[0] = [Edge(end: n, word: Word(text: input, cost: 0))]
            if let date = Self.date(input, separator: isoDate ? "-" : "/") {
                graph[0].append(Edge(end: n, word: Word(text: date, cost: 100)))
            }
            return (raw, graph)
        }
        let topics = dictionary == nil ? [] : Self.previousSentenceTopics(in: context)
        let usageContext = String(context.suffix(12))
        let technicalTerm = Self.committedTechnicalTerm(in: context)
        let writingMedium = technicalTerm.map { $0.particle == "で" && Self.writingMedia.contains($0.name) } == true
        var separatedGlides: Set<Int> = []
        let kana = reading(raw, keys: keys) { separatedGlides.insert($0) }
        let date = hasIdentifier ? nil : Self.spokenDate(kana)
        let prefersYesterday = dictionary != nil && !topics.contains("機能") && Self.hasPastNarrative(kana)
        func words(_ reading: String, in lexicon: Mozc) -> (words: [Word], hasLonger: Bool) {
            lookups?.words(reading, in: lexicon) ?? lexicon.words(reading)
        }
        var nasalContinuations: [Int: Bool] = [:]
        func hasNasalContinuation(at start: Int, in keys: [Character], dictionary: Mozc) -> Bool {
            if let result = nasalContinuations[start] { return result }
            let result = self.hasWordContinuation(at: start, in: keys) { words($0, in: dictionary) }
            nasalContinuations[start] = result
            return result
        }
        var reachable = [Bool](repeating: !reachableOnly, count: n + 1)
        reachable[0] = true
        var cues: [Int: Cue] = [:]
        if dictionary != nil {
            if let technicalTerm, technicalTerm.particle == "の", Self.programmingLanguages.contains(technicalTerm.name) {
                cues[0] = .programmingLanguage
            } else if !context.isEmpty, keys.starts(with: "gennin"), Self.followsWrittenCauseCue(context) {
                cues[0] = .cause
            }
        }
        func addLanguageCue(_ word: String, endingAt end: Int, in keys: [Character]) {
            guard dictionary != nil, end < keys.count, Self.programmingLanguages.contains(word),
                  user[word.lowercased()] == nil, user["no"] == nil, user["の"] == nil else { return }
            let (particle, length) = romaji.step(keys, at: end, final: true)
            if particle == "の", end + length < keys.count { cues[end + length] = .programmingLanguage }
        }
        let prefixKeys = identifier.map { Array(keys[..<$0.lowerBound]) } ?? keys
        var englishPrefixEnd: Int?
        var compoundAliases: [Int: (start: Int, indices: [Int])] = [:]
        for i in keys.indices where reachable[i] {
            var row: [Edge] = []
            defer { graph[i] = row }
            var userOverrideEnd = i
            var hasUserOverride: Bool { userOverrideEnd > i }
            var bonuses: [(index: Int, amount: Int)] = []
            let cue = cues[i]
            var alternatives: [(edge: Edge, overrideThreshold: Int)] = []

            func addAlternative(_ end: Int, _ word: Word, costAdjustment: Int, overrideThreshold: Int? = nil) {
                let adjusted = Word(text: word.text, cost: word.cost + costAdjustment, left: word.left, right: word.right)
                alternatives.append((Edge(end: end, word: adjusted), overrideThreshold ?? i))
            }
            func add(_ end: Int, _ word: Word) {
                reachable[end] = true
                row.append(Edge(end: end, word: word))
            }

            func addUserWords(_ reading: String, endingAt end: Int) {
                for word in user[reading, default: []] {
                    userOverrideEnd = max(userOverrideEnd, end)
                    add(end, Word(text: word, cost: -500))
                }
            }

            func addFallbackWords(_ kana: String, endingAt end: Int) {
                guard dictionary?.hasConnections != true, let choices = Self.japanese[kana] else { return }
                for (index, text) in choices.enumerated() {
                    add(end, Word(text: text, cost: 800 + index * 100))
                }
            }

            while let product = sentenceProducts.first, product.upperBound <= i {
                sentenceProducts.removeFirst()
            }
            if let identifier = identifier ?? sentenceProducts.first, identifier.contains(i) {
                if i == identifier.lowerBound {
                    let word = clock?.text ?? String(raw[identifier])
                    if hasUserEntries,
                       identifier == shortcutIdentifier || identifier == callIdentifier || (identifier.count <= 32
                           && keys[identifier].allSatisfy(Self.isLiteralIdentifierKey)
                           && keys[identifier].contains(where: \.isLetter)) {
                        addUserWords(String(keys[identifier]), endingAt: identifier.upperBound)
                    }
                    if identifier.upperBound < n, let product = Self.productIdentifiers[word], product != word {
                        add(identifier.upperBound, Word(text: product, cost: 0))
                    }
                    add(identifier.upperBound, Word(text: word, cost: 0))
                    addLanguageCue(word, endingAt: identifier.upperBound, in: keys)
                }
                continue
            }
            let keys = i < prefixKeys.count ? prefixKeys : keys
            let n = keys.count
            if let first = keys[i].asciiValue, (97...122).contains(first) {
                let userMaxLength = min(32, userScanLengths[Unicode.Scalar(first), default: 0])
                let englishLengths: UInt32
                if i + 1 < n, let second = keys[i + 1].asciiValue, (97...122).contains(second) {
                    englishLengths = Self.englishScanLengths[Int(first - 97) * 26 + Int(second - 97)]
                } else {
                    englishLengths = 0
                }
                var lengths = englishLengths | (UInt32.max >> (32 - userMaxLength))
                var checkedEnd = i
                while lengths != 0 {
                    let length = lengths.trailingZeroBitCount + 1
                    let end = i + length
                    guard end <= n else { break }
                    if !lowercaseLetters {
                        guard keys[checkedEnd..<end].allSatisfy({ $0.isASCII && $0.isLetter }) else { break }
                        checkedEnd = end
                    }
                    let bit: UInt32 = 1 << (length - 1)
                    lengths ^= bit
                    let key = lowercaseLetters
                        ? String(decoding: bytes.dropFirst(i).prefix(length), as: UTF8.self)
                        : String(keys[i..<end])
                    if englishLengths & bit != 0, let word = Self.englishWords[key],
                       !Self.productKeys.contains(key) || (productBoundary(keys, at: end)
                           && (end == n || !raw[end].isUppercase)
                           && (raw[i..<end].elementsEqual(key) || raw[i..<end].elementsEqual(word.text))) {
                        let uppercase = raw[i].isUppercase
                        if uppercase || (!Self.romajiEnglish.whole.contains(key)
                            && !Self.continuesKana(key, at: i, end: end, in: keys))
                            || (i == 0 && end < n && key == "rake"
                                && particleBody(raw[end..<n])?.isEmpty == false)
                            || (end < n && Self.productKeys.contains(key)
                                && (i == 0 || raw[i - 1] == "." || raw[i - 1] == "。")
                                && Self.hasProductSuffix(raw[end..<n].prefix { $0 != "." && $0 != "。" })) {
                            let bonus = uppercase || (i == 0 && context.last?.isASCII == true) ? 500 : 0
                            let noun = key == "ai" && !uppercase ? aiNoun : nil
                            let ambiguityCost = noun == nil ? 0 : 500
                            add(end, Word(text: word.text, cost: word.cost - bias - bonus + ambiguityCost,
                                            left: noun?.left ?? 0, right: noun?.right ?? 0))
                            if i == 0 { englishPrefixEnd = end }
                            addLanguageCue(word.text, endingAt: end, in: keys)
                        }
                    }
                    if englishLengths & bit != 0, let correction = Self.corrections[key] {
                        if let dictionary, correction.text.first?.isASCII == false,
                           let exact = words(reading(key), in: dictionary).words.min(by: { $0.cost < $1.cost }),
                           exact.text.unicodeScalars.contains(where: { $0.properties.isIdeographic }) {
                            add(end, Word(text: correction.text, cost: max(correction.cost, exact.cost + 100),
                                          left: exact.left, right: exact.right))
                        } else {
                            add(end, correction)
                        }
                    }
                    if length <= userMaxLength { addUserWords(key, endingAt: end) }
                }
            }
            var kana = ""
            var lookup = dictionary
            var j = i
            var previous = i
            var userRemaining = 0
            while j < n, j - i < 64 {
                let (part, length) = romaji.step(keys, at: j, final: true)
                let end = j + length
                if part.utf8.allSatisfy({ $0 < 128 }) {
                    if i == j {
                        add(end, Word(text: String(raw[i..<end]), cost: keys[i].isLetter ? 9000 : 800))
                        var k = end
                        while k < n, keys[k].isLetter, keys[k].isASCII,
                              romaji.step(keys, at: k, final: true).0.first?.isASCII == true {
                            k += 1
                        }
                        if k > end, !romaji.prefixes.contains(String(keys[i..<k])) {
                            add(k, Word(text: String(raw[i..<k]), cost: 5000 - bias))
                        }
                    }
                    break
                }
                if previous > i, j + 4 < n, Self.isNasalBoundary(at: j, in: keys, part: part, length: length),
                   !hasUserOverride, let lexicon = lookup {
                    let matches = words(kana + "ん", in: lexicon).words
                    if !matches.isEmpty, hasNasalContinuation(at: j + 1, in: keys, dictionary: lexicon) {
                        let politeContinuation = (part == "の" && consumeKana("おねがいします", in: keys, at: j + 1) != nil)
                            || (part == "な" && consumeKana("ありがとう", in: keys, at: j + 1) != nil)
                        for word in matches { addAlternative(j + 1, word, costAdjustment: politeContinuation ? 0 : 5000) }
                    }
                }
                let alreadyNasal = keys[j] == "n" && j == previous + 1 && keys[previous] == "n" && kana.hasSuffix("ん")
                let glide = length == 3 && keys[j] == "n" && keys[j + 1] == "y"
                var alternate = glide ? Self.nasalGlides[part] : nil
                if alreadyNasal, length == 2, (userRemaining > 0 || (lookup != nil && userOverrideEnd < n)),
                   let (syllable, vowel) = Self.nasalVowels[keys[j + 1]], part == syllable,
                   romaji.step(keys, at: j + 1, final: true) == (vowel, 1) {
                    alternate = vowel
                }
                if let alternate {
                    let doubledGlide = alreadyNasal && glide
                    let glidePenalty = doubledGlide && separatedGlides.contains(j) ? 0 : 2700
                    var variantPenalty = glide ? glidePenalty : 2400
                    if !glide, i == 0, end == n, let lexicon = lookup, words(kana + part, in: lexicon).words.isEmpty {
                        variantPenalty -= 1100
                    }
                    var variant = kana + (alreadyNasal ? "" : "ん") + alternate
                    var variantEnd = end
                    var variantLookup = lookup
                    var variantUserRemaining = glide ? 0 : userRemaining - alternate.unicodeScalars.count
                    while variantEnd - i <= 64 {
                        let (suffix, count) = variantEnd < n ? romaji.step(keys, at: variantEnd, final: true) : ("", 0)
                        if doubledGlide {
                            addUserWords(variant, endingAt: variantEnd)
                            addFallbackWords(variant, endingAt: variantEnd)
                        }
                        if !glide || !hasUserOverride {
                            let matches = variantLookup.map { words(variant, in: $0) }
                            let particles = "はがをにでのともへ。！？、!?"
                            let boundary = variantEnd == n || particles.contains(suffix)
                            let after = variantEnd + count
                            let next = !glide && !boundary && after < n ? romaji.step(keys, at: after, final: true) : ("", 0)
                            let shortSuffix = !glide && !boundary && (after == n || particles.contains(next.0))
                            let penalty = variantPenalty + (shortSuffix ? 5000 : 0)
                            if !glide, variantUserRemaining >= 0, let registrations = user[variant] {
                                let entry = matches?.words.min(by: { $0.cost < $1.cost }) ?? Word(text: variant, cost: 4500)
                                for text in registrations {
                                    let word = Word(text: text, cost: entry.cost, left: entry.left, right: entry.right)
                                    addAlternative(variantEnd, word, costAdjustment: penalty, overrideThreshold: variantEnd + 1)
                                }
                            }
                            for word in matches?.words ?? [] {
                                let cause = boundary && cue == .cause && variant == "げんいん" && word.text == "原因"
                                    && keys[i..<variantEnd].starts(with: "gennin")
                                addAlternative(variantEnd, word, costAdjustment: cause ? 500 : penalty,
                                               overrideThreshold: glide ? nil : variantEnd)
                            }
                            if matches?.hasLonger != true { variantLookup = nil }
                        } else {
                            variantLookup = nil
                        }
                        guard variantEnd < n, variantLookup != nil || variantUserRemaining > 0 || (doubledGlide &&
                            (userRemaining > 0 || dictionary?.hasConnections != true)) else { break }
                        guard !suffix.utf8.allSatisfy({ $0 < 128 }) else { break }
                        variant += suffix
                        if !glide { variantUserRemaining -= suffix.unicodeScalars.count }
                        variantEnd += count
                    }
                }
                kana += part
                if i == j {
                    add(end, Word(text: part, cost: 7500))
                    let katakana = part.kana(offset: 96)
                    if katakana != part { add(end, Word(text: katakana, cost: 7800)) }
                    if !userScanLengths.isEmpty,
                       let first = part.decomposedStringWithCanonicalMapping.unicodeScalars.first {
                        // A subsequent piece can reorder leading combining marks.
                        userRemaining = first.properties.canonicalCombiningClass == .notReordered
                            ? userScanLengths[first, default: 0] : Int.max
                    }
                }
                if userRemaining > 0 {
                    // The scalar count of each piece is a lower bound on its decomposed length.
                    userRemaining -= part.unicodeScalars.count
                    if userRemaining >= 0 { addUserWords(kana, endingAt: end) }
                }
                if let lexicon = lookup {
                    let cached = lookups?.entry(kana, in: lexicon)
                    var matches = cached?.matches ?? lexicon.words(kana)
                    let aliasHead = hasUserEntries && !matches.words.isEmpty && end > i + 2 && !keys[i].isASCII
                        && kana.prefix(2).unicodeScalars.allSatisfy(\.properties.isIdeographic)
                        && kana.dropFirst(2).unicodeScalars.allSatisfy({ (0x3041...0x3096).contains($0.value) })
                        ? kana.prefix(2) : nil
                    if let aliasHead,
                       userOverrideEnd == i + 2 || user[String(kana.dropFirst(2))] != nil || user[String(keys[(i + 2)..<end])] != nil {
                        matches.words.removeAll { $0.text.count == 4 && $0.text.hasPrefix(aliasHead) }
                    }
                    let rules = cached != nil ? cached?.rules : (matches.words.isEmpty ? nil : Self.lexicalRules[kana])
                    if end + 1 < n, !hasUserOverride, !matches.words.isEmpty {
                        if let match = rules?.nounCue, matches.words.contains(where: { $0.text == match.noun }) {
                            let (particle, length) = romaji.step(keys, at: end, final: true)
                            if particle == match.particle { cues[end + length] = match.cue }
                        }
                        if cue == .meal, let following = consumeKana("に", in: keys, at: end), following < n {
                            cues[following] = .choice
                        }
                    }
                    var preference = matches.words.isEmpty ? nil : cue?.preferredVerb(kana)
                        ?? rules.flatMap { rules in
                            everydayPreference(for: rules.everyday, after: end, in: keys, cue: cue)
                                ?? preferredUsage(kana, in: keys, from: i, to: end, context: usageContext,
                                                  writingMedium: i == 0 && writingMedium, rules: rules)
                        }
                    if i == 0, !context.isEmpty, preference == nil, !hasUserOverride, identifier == nil, englishPrefixEnd == nil {
                        preference = compoundPreference(kana, words: matches.words, after: end, in: keys,
                                                        context: context, dictionary: lexicon, lookups: &lookups)
                    }
                    if let preference, preference.text == "健診", kana == "けんしん",
                       !matches.words.contains(where: { $0.text == preference.text }),
                       let exam = matches.words.first(where: { $0.text == "検診" }) {
                        let checkup = Word(text: preference.text, cost: exam.cost, left: exam.left, right: exam.right)
                        addAlternative(end, checkup, costAdjustment: -preference.bonus)
                    }
                    let programmingNoun = cue == .programmingLanguage && (kana == "こうど" || kana == "かた")
                        && programmingNounBoundary(keys, after: end)
                    if programmingNoun, kana == "こうど", keys[i..<end].elementsEqual("koudo"),
                       let code = words("こーど", in: lexicon).words.first(where: { $0.text == "コード" }) {
                        addAlternative(end, code, costAdjustment: -500)
                    }
                    let prefersType = programmingNoun && kana == "かた" && keys[i..<end].elementsEqual("kata")
                    var prefersMeet = false
                    if end + 1 < n, !matches.words.isEmpty, kana == "あい" {
                        let (next, length) = romaji.step(keys, at: end, final: true)
                        let following = end + length
                        prefersMeet = next == "た" && following < n && romaji.step(keys, at: following, final: true).0 == "い"
                    }
                    if !matches.words.isEmpty { reachable[end] = true }
                    for word in matches.words {
                        if let aliasHead, word.text.count == 4, word.text.hasPrefix(aliasHead) {
                            compoundAliases[i + 2, default: (i, [])].indices.append(row.count)
                        }
                        if prefersMeet, word.text == "会い" {
                            bonuses.append((row.count, 800))
                        } else if i == 0, !topics.isEmpty, topics.contains(word.text[...]) {
                            bonuses.append((row.count, 2300))
                        } else if i == 0, prefersYesterday, kana == "きのう", word.text == "昨日" {
                            bonuses.append((row.count, 1100))
                        } else if prefersType, word.text == "型" {
                            bonuses.append((row.count, i == 0 ? 1650 : 3300))
                        } else if let preference, word.text == preference.text {
                            bonuses.append((row.count, preference.bonus))
                        }
                        row.append(Edge(end: end, word: word))
                    }
                    if !matches.hasLonger { lookup = nil }
                }
                addFallbackWords(kana, endingAt: end)
                previous = j
                j = end
                if dictionary?.hasConnections == true && lookup == nil && userRemaining <= 0 { break }
            }
            if hasUserOverride, let (start, indices) = compoundAliases[i] {
                for index in indices.reversed() where graph[start][index].end < userOverrideEnd {
                    graph[start].remove(at: index)
                }
            }
            if !hasUserOverride {
                if i == 0, let date, let end = consumeKana(date.reading[...], in: keys, at: i) {
                    let day = dictionary.flatMap { words("ついたち", in: $0).words.first { $0.text == "1日" } }
                    add(end, Word(text: date.text, cost: 100, left: day?.left ?? 0, right: day?.right ?? 0))
                    if let following = consumeKana("に", in: keys, at: end), following < n {
                        cues[following] = .appointment
                    }
                }
                for (index, bonus) in bonuses {
                    let word = row[index].word
                    row[index].word = Word(text: word.text, cost: word.cost - bonus,
                                           left: word.left, right: word.right)
                }
            }
            for (edge, threshold) in alternatives where !hasUserOverride || userOverrideEnd < threshold {
                add(edge.end, edge.word)
            }
        }
        let letters = kana.filter { $0.isASCII && $0.isLetter }
        let kanaCount = kana.count
        let pending = !letters.isEmpty && letters.count < kanaCount && kana.hasSuffix(letters)
            && romaji.prefixes.contains(letters.lowercased())
        let opaque = !letters.isEmpty && !pending
        let penalty = dictionary == nil ? 0 : kanaCount * 4500
        var preferRaw = !hasIdentifier && opaque && letters.count * 2 > kanaCount
        // A known English prefix can inflate the count of letters left after romaji conversion.
        if preferRaw, let englishPrefixEnd, englishPrefixEnd < n,
           let body = particleBody(raw[englishPrefixEnd...]), body.count >= 2 {
            let suffix = String(body)
            let hasFallbackWord = dictionary?.hasConnections != true && Self.japanese[suffix] != nil
            preferRaw = user[suffix] == nil && !hasFallbackWord
                && (dictionary.map { words(suffix, in: $0).words.isEmpty } ?? true)
        }
        let rawCost = preferRaw ? 4500 : 18000 + penalty
        let kanaCost = opaque ? 16000 + penalty : (pending ? 7000 : 12000) + penalty
        var fallback = [Word(text: input, cost: rawCost - bias)]
        if !hasIdentifier || clock != nil {
            fallback.append(Word(text: kana, cost: kanaCost))
            fallback.append(Word(text: kana.kana(offset: 96), cost: kanaCost + 500))
        }
        for word in fallback {
            graph[0].append(Edge(end: n, word: word))
        }
        return (raw, graph)
    }

    public func candidates(_ input: String, context: String = "", limit: Int = 9) -> [Candidate] {
        var lookups: Mozc.Lookups?
        return candidates(input, context: context, limit: limit, lookups: &lookups)
    }

    func candidates(_ input: String, context: String, limit: Int, after preceding: Segment? = nil,
                    lookups: inout Mozc.Lookups?) -> [Candidate] {
        guard !input.isEmpty, limit > 0 else { return [] }
        return candidates(candidateGraph(input, context: context, after: preceding, lookups: &lookups), limit: limit)
    }

    struct CandidateGraph: Sendable {
        fileprivate let input: String
        fileprivate let edges: [[Edge]]
        fileprivate let precedingRight: Int
    }

    func candidateGraph(_ input: String, context: String, after preceding: Segment? = nil,
                        lookups: inout Mozc.Lookups?) -> CandidateGraph {
        let (_, graph) = edges(input, context: context, reachableOnly: true, lookups: &lookups)
        var right = 0
        if let preceding, preceding.text.last != "。", let dictionary, dictionary.hasConnections,
           !registeredWords(for: preceding.raw).contains(preceding.text) {
            let kana = reading(preceding.raw)
            let words = lookups?.words(kana, in: dictionary) ?? dictionary.words(kana)
            let matches = words.words.lazy.filter { $0.text == preceding.text }
            if let match = matches.first, matches.allSatisfy({ $0.right == match.right }) {
                right = match.right
            }
        }
        return CandidateGraph(input: input, edges: graph, precedingRight: right)
    }

    func candidates(_ candidateGraph: CandidateGraph, limit: Int) -> [Candidate] {
        let input = candidateGraph.input
        let graph = candidateGraph.edges
        let end = graph.count
        guard end > 0, limit > 0 else { return [] }

        struct Key: Hashable {
            let position: Int
            let right: Int
            let text: String
            let textHash: Int

            func hash(into hasher: inout Hasher) {
                hasher.combine(position)
                hasher.combine(right)
                hasher.combine(textHash)
            }
        }
        struct Prefix {
            let position: Int
            let parent: Int
            let edge: Int
            let text: String
        }
        struct Path {
            let parent: Int
            let edge: Int
            let end: Int
            let cost: Int
            let estimate: Int
            let order: Int

            func precedes(_ other: Path) -> Bool {
                (estimate, -end, order) < (other.estimate, -other.end, other.order)
            }
        }

        func search(_ matrix: UnsafeRawBufferPointer, _ width: Int) -> [Candidate] {
            let costs = ConnectionCosts(matrix: matrix, width: width)
            func connectionCostIndex(_ pos: Int) -> Int {
                UInt(bitPattern: pos) < width ? pos : width
            }
            var rightSlots = [Int](repeating: -1, count: width + 1)
            var rightPOS = [connectionCostIndex(candidateGraph.precedingRight)]
            rightSlots[rightPOS[0]] = 0
            for row in graph {
                for edge in row {
                    let right = connectionCostIndex(edge.word.right)
                    if rightSlots[right] == -1 {
                        rightSlots[right] = rightPOS.count
                        rightPOS.append(right)
                    }
                }
            }
            let stride = rightPOS.count
            var reachable = [Bool](repeating: false, count: end + 1)
            reachable[0] = true
            var remainingCost = [Int](repeating: .max, count: (end + 1) * stride)
            remainingCost[0] = 0
            for row in graph {
                for edge in row {
                    let right = connectionCostIndex(edge.word.right)
                    reachable[edge.end] = true
                    remainingCost[edge.end * stride + rightSlots[right]] = edge.end == end ? costs.connection(right, 0) : 0
                }
            }
            var byLeft = [Int](repeating: .max, count: width + 1)
            var leftPOS = [Int]()
            for i in graph.indices.reversed() where reachable[i] {
                for edge in graph[i] {
                    let right = connectionCostIndex(edge.word.right)
                    let rest = remainingCost[edge.end * stride + rightSlots[right]]
                    guard rest != .max else { continue }
                    let left = connectionCostIndex(edge.word.left)
                    if byLeft[left] == .max { leftPOS.append(left) }
                    byLeft[left] = min(byLeft[left], edge.word.cost + rest)
                }
                for (slot, right) in rightPOS.enumerated() where remainingCost[i * stride + slot] != .max {
                    var cheapest = Int.max
                    for left in leftPOS {
                        cheapest = min(cheapest, byLeft[left] + costs.connection(right, left))
                    }
                    remainingCost[i * stride + slot] = cheapest
                }
                for left in leftPOS { byLeft[left] = .max }
                leftPOS.removeAll(keepingCapacity: true)
            }

            var prefixes = [Prefix(position: 0, parent: 0, edge: 0, text: "")]
            var settled = Set<Key>()
            var pending: [Path] = []
            var order = 0
            let firstOnly = limit == 1

            func enqueue(_ position: Int, _ right: Int, _ cost: Int) {
                let parent = prefixes.count - 1
                var best: Path?
                for (index, edge) in graph[position].enumerated() {
                    let nextRight = connectionCostIndex(edge.word.right)
                    let rest = remainingCost[edge.end * stride + rightSlots[nextRight]]
                    guard rest != .max else { continue }
                    let nextCost = cost + edge.word.cost + costs.connection(right, edge.word.left)
                    let path = Path(parent: parent, edge: index, end: edge.end, cost: nextCost,
                                    estimate: nextCost + rest, order: order)
                    order += 1
                    if firstOnly {
                        if let best, !path.precedes(best) { continue }
                        best = path
                        continue
                    }
                    var child = pending.count
                    pending.append(path)
                    while child > 0 {
                        let above = (child - 1) / 2
                        guard path.precedes(pending[above]) else { break }
                        pending[child] = pending[above]
                        child = above
                    }
                    pending[child] = path
                }
                if let best { pending.append(best) }
            }

            enqueue(0, candidateGraph.precedingRight, 0)
            var result = [Candidate]()
            var rawIndices = [String.Index]()
            func segment(_ edge: Edge, from start: Int) -> Segment {
                if start == 0 && edge.end == end { return Segment(raw: input, text: edge.word.text) }
                if rawIndices.isEmpty {
                    rawIndices = Array(input.indices)
                    rawIndices.append(input.endIndex)
                }
                return Segment(raw: String(input[rawIndices[start]..<rawIndices[edge.end]]), text: edge.word.text)
            }
            while let path = pending.first {
                let last = pending.removeLast()
                if !pending.isEmpty {
                    var parent = 0
                    while 2 * parent + 1 < pending.count {
                        var child = 2 * parent + 1
                        if child + 1 < pending.count, pending[child + 1].precedes(pending[child]) {
                            child += 1
                        }
                        guard pending[child].precedes(last) else { break }
                        pending[parent] = pending[child]
                        parent = child
                    }
                    pending[parent] = last
                }

                let prefix = prefixes[path.parent]
                let edge = graph[prefix.position][path.edge]
                let right = width == 0 || path.end == end ? 0 : edge.word.right
                var text = ""
                if !firstOnly {
                    text = prefix.text + edge.word.text
                    guard settled.insert(Key(position: path.end, right: right, text: text, textHash: text.hashValue)).inserted else {
                        continue
                    }
                }
                if path.end == end {
                    var segments = [segment(edge, from: prefix.position)]
                    var parent = path.parent
                    while parent != 0 {
                        let prefix = prefixes[parent]
                        parent = prefix.parent
                        let start = prefixes[parent].position
                        segments.append(segment(graph[start][prefix.edge], from: start))
                    }
                    result.append(Candidate(segments: segments.reversed(), cost: path.estimate))
                    if result.count == limit { break }
                    continue
                }
                prefixes.append(Prefix(position: path.end, parent: path.parent, edge: path.edge, text: text))
                enqueue(path.end, right, path.cost)
            }
            return result
        }

        return dictionary?.withConnectionMatrix(search) ?? search(UnsafeRawBufferPointer(start: nil, count: 0), 0)
    }

    static func numericTime(_ input: String) -> (hour: Int, minute: Int, end: Int)? {
        guard let first = input.utf8.first, (48...57).contains(first), input.utf8.prefix(3).contains(UInt8(ascii: ":")),
              let match = input.prefixMatch(of: /([0-9]{1,2}):([0-9]{2})(?![0-9:])/),
              let hour = Int(match.1), hour < 24, let minute = Int(match.2), minute < 60 else { return nil }
        return (hour, minute, match.0.utf8.count)
    }

    private static func date(_ input: String, separator: Character) -> String? {
        let parts = input.split(separator: separator, omittingEmptySubsequences: false)
        guard parts.count == 3, let year = Int(parts[0]), (1...9999).contains(year),
              let month = Int(parts[1]), let day = Int(parts[2]),
              (1...12).contains(month), (1...31).contains(day) else { return nil }
        return calendarDate(year: year, month: month, day: day)
    }

    private static func calendarDate(year: Int?, month: Int, day: Int) -> String? {
        let leapYear = 2000
        let parts = DateComponents(year: year ?? leapYear, month: month, day: day)
        guard parts.isValidDate(in: Calendar(identifier: .gregorian)) else { return nil }
        return (year.map { "\($0)年" } ?? "") + "\(month)月\(day)日"
    }

    static let dateNumbers: [String: Int] = {
        let tens = ["", "じゅう", "にじゅう", "さんじゅう", "よんじゅう", "ごじゅう",
                    "ろくじゅう", "ななじゅう", "はちじゅう", "きゅうじゅう"]
        let units = ["": 0, "いち": 1, "に": 2, "さん": 3, "よ": 4, "よん": 4, "ご": 5,
                     "ろく": 6, "しち": 7, "なな": 7, "はち": 8, "く": 9, "きゅう": 9]
        var numbers = [String: Int]()
        for (index, prefix) in tens.enumerated() {
            for (unit, value) in units { numbers[prefix + unit] = index * 10 + value }
        }
        return numbers
    }()

    private static let dateDays: [String: Int] = {
        var days = ["ついたち": 1, "ふつか": 2, "みっか": 3, "よっか": 4, "いつか": 5, "むいか": 6,
                    "なのか": 7, "ようか": 8, "ここのか": 9, "とおか": 10, "じゅうよっか": 14,
                    "はつか": 20, "にじゅうよっか": 24]
        for (number, value) in dateNumbers where value == 1 || (11...31).contains(value) {
            days[number + "にち"] = value
        }
        return days
    }()

    private static func spokenDate(_ kana: String) -> (reading: String, text: String)? {
        guard kana.utf8.count >= 15, let marker = kana.firstRange(of: "がつ") else { return nil }
        var monthReading = kana[..<marker.lowerBound]
        var year: Int?
        if let separator = monthReading.firstRange(of: "ねん") {
            let number = monthReading[..<separator.lowerBound]
            let prefix = number.hasPrefix("にせん") ? "にせん" : "せんきゅうひゃく"
            guard number.hasPrefix(prefix), let suffix = dateNumbers[String(number.dropFirst(prefix.count))] else { return nil }
            year = (prefix == "にせん" ? 2000 : 1900) + suffix
            monthReading = monthReading[separator.upperBound...]
        }
        let rest = kana[marker.upperBound...]
        guard let month = monthReading == "し" ? 4 : dateNumbers[String(monthReading)], (1...12).contains(month),
              let (reading, day) = dateDays.first(where: { rest.hasPrefix($0.key) }),
              !rest.dropFirst(reading.count).hasPrefix("かん"),
              let text = calendarDate(year: year, month: month, day: day) else { return nil }
        return (String(kana[..<marker.upperBound]) + reading, text)
    }

    private static let englishWithCorrections = """
    GitHub push Swift git pull commit code test API macOS Apple Google English Hello world
    tir Ruby Python JavaScript TypeScript Markdown Slack Xcode mac Linux Windows iOS
    branch main build merge request file open issue server client terminal editor app
    review update software project email read write web cloud SwiftUI AI ChatGPT
    """.split(whereSeparator: \.isWhitespace).map(String.init)

    private static let additionalEnglish = """
    Rails Bundler gem rake Gemfile Rakefile RSpec RuboCop Minitest Sinatra Hanami Sidekiq Puma RubyGems
    rbenv asdf mise Prism Rubinius RubyMine ActiveRecord Hotwire Turbo Zeitwerk YJIT mruby
    PostgreSQL MySQL SQLite Redis Docker Dockerfile Kubernetes Terraform Ansible Jenkins
    Bash zsh fish PowerShell Homebrew npm pnpm yarn Vite Webpack Node React Vue Angular
    Svelte NextJS Deno Rust Cargo Kotlin Java Scala Clojure Elixir Erlang Haskell Perl PHP Zig Go
    GraphQL REST HTTP HTTPS DNS JSON YAML TOML XML CSV TSV HTML CSS SQL TCP UDP TLS SSH UUID URL
    CLI SDK PDF UTF CPU GPU SSHFS CI CD UI UX PR QA IDE DB VM IP OS
    README CHANGELOG Makefile license lockfile config env log package plugin library framework
    curl wget grep ripgrep awk sed chmod chown mkdir rmdir rsync sudo tmux vim emacs neovim
    fetch checkout clone rebase stash diff status revert reset remote upstream tag
    debug deploy restart release version patch upgrade install uninstall import export class
    function method module interface protocol struct enum callback exception error warning
    fix feature refactor parser format lint suite worker queue handler middleware endpoint
    schema migration index query cache proxy session token timeout retry fallback default flag
    frontend backend repository source script console manager runtime compiler benchmark
    Chrome Firefox Safari Edge VSCode IntelliJ Cursor Codex Claude Gemini Copilot Zoom Teams
    Notion Figma Discord Outlook Gmail Excel PowerPoint Word Keynote Numbers Pages Finder
    spreadsheet document slide presentation meeting agenda minutes calendar schedule deadline
    task ticket report summary screenshot attachment feedback draft comment approval invoice
    irb iPhone localhost PyTorch ping mail
    """.split(whereSeparator: \.isWhitespace).map(String.init)

    private static let english = englishWithCorrections + additionalEnglish
    private static let products: [(key: String, text: String)] = [
        ("githubactions", "GitHub Actions"),
        ("githubcopilot", "GitHub Copilot"),
        ("dockercompose", "Docker Compose"),
        ("rubyonrails", "Ruby on Rails"),
        ("nodejs", "Node.js"),
        ("reactnative", "React Native"),
        ("visualstudiocode", "Visual Studio Code"),
        ("intellijidea", "IntelliJ IDEA"),
    ] + ["GitLab", "Bitbucket", "Vercel", "Confluence", "Jira", "AWS", "IME"].map { ($0.lowercased(), $0) }
    private static let productIdentifiers = Dictionary(uniqueKeysWithValues: products.map {
        ($0.text.filter { $0 != " " }, $0.text)
    })
    private static let productKeys = Set(products.map(\.key))
    private static let englishEntries = english.map { (key: $0.lowercased(), text: $0) } + products

    static func isPreviewProductPrefix(_ input: Substring) -> Bool {
        productKeys.contains { $0.hasPrefix(input) }
    }

    func joinsPreviewProductName(_ key: String, in input: Substring) -> Bool {
        guard Self.romajiEnglish.whole.contains(key), Self.productKeys.contains(key),
              key.count < input.count else { return false }
        let suffix = input.dropFirst(key.count)
        return suffix.first?.isUppercase == false && productBoundary(Array(suffix), at: 0)
    }

    static func hasProductSentenceBoundary(_ segments: [Segment]) -> Bool {
        guard let product = segments.firstIndex(where: { productIdentifiers[$0.raw] != nil }),
              let period = segments[(product + 1)...].lastIndex(where: { $0.text.last == "。" }) else { return false }
        let tail = segments[(period + 1)...]
        if let next = tail.first, productIdentifiers[next.raw] != nil { return true }
        let keys = tail.map(\.raw).joined()
        return productIdentifiers.keys.contains { $0.hasPrefix(keys) }
    }

    private func consecutiveProductIdentifiers(in raw: [Character]) -> [Range<Int>] {
        var identifiers: [Range<Int>] = []
        var start = 0
        while start < raw.count {
            let nameStart = raw[start...].prefix { !$0.isUppercase && $0 != "." && $0 != "。" }.endIndex
            guard nameStart < raw.count,
                  let name = Self.identifierWords[raw[nameStart], default: []].first(where: {
                      Self.productIdentifiers[$0] != nil && raw[nameStart...].starts(with: $0)
                  }), japaneseReading(raw[start..<nameStart]) != nil else { return [] }

            let end = nameStart + name.count
            let period = raw[end...].firstIndex { $0 == "." || $0 == "。" } ?? raw.endIndex
            guard Self.hasProductSuffix(raw[end..<period]) else { return [] }
            identifiers.append(nameStart..<end)
            start = period + 1
        }
        return identifiers.count > 1 ? identifiers : []
    }

    private static func hasProductSuffix(_ input: ArraySlice<Character>) -> Bool {
        // The built-in romaji table keeps dictionary-specific mappings from reading code as kana.
        guard let body = Engine().particleBody(input), body.count >= 2,
              body.prefix(2).allSatisfy(\.isLetter), !body.contains(where: \.isASCII) else { return false }
        return englishWords[String(input)] == nil
    }

    private func productBoundary(_ keys: [Character], at end: Int) -> Bool {
        if end == keys.count { return true }
        let (next, length) = romaji.step(keys, at: end, final: false)
        return Self.japaneseParticles.contains { $0.hasPrefix(next) }
            || (end + length == keys.count && romaji.prefixes.contains(next))
    }

    private static let identifierWords = Dictionary(grouping: english.map { word in
        word.contains(where: \.isUppercase) ? word : word.prefix(1).uppercased() + word.dropFirst()
    } + productIdentifiers.keys, by: { $0[$0.startIndex] })

    private static func continuesKana(_ key: String, at start: Int, end: Int, in keys: [Character]) -> Bool {
        guard end < keys.count, let offset = Self.romajiEnglish.pending[key] else { return false }
        // Use the same boundary rules with and without a dictionary.
        let (kana, _) = Romaji.englishBoundary.step(keys, at: start + offset, final: true)
        return !kana.utf8.allSatisfy { $0 < 128 }
    }

    private static let romajiEnglish: (whole: Set<String>, pending: [String: Int]) = {
        // The installed romaji table also maps these abbreviations to kana.
        var whole: Set<String> = ["ci", "qa"]
        var pending: [String: Int] = [:]
        for word in additionalEnglish + products.map(\.text) where word.count <= 6 {
            let key = word.lowercased()
            let keys = Array(key)
            var i = 0
            while i < keys.count {
                let (kana, count) = Romaji.englishBoundary.step(keys, at: i, final: true)
                if kana.utf8.allSatisfy({ $0 < 128 }) { break }
                i += count
            }
            if i == keys.count {
                whole.insert(key)
            } else if keys.count - i < 4 {
                pending[key] = i
            }
        }
        return (whole, pending)
    }()

    private static let englishWords = Dictionary(uniqueKeysWithValues: englishEntries.enumerated().map { index, entry in
        (entry.key, Word(text: entry.text, cost: 1000 + index * 5))
    })

    private static let englishPrefixes = Set(englishWords.keys.flatMap { word in
        word.indices.dropFirst().map { String(word[..<$0]) }
    })

    private static let englishScanLengths: [UInt32] = {
        var lengths = [UInt32](repeating: 0, count: 26 * 26)
        for words in [englishWords.keys, corrections.keys] {
            for word in words {
                var bytes = word.utf8.makeIterator()
                guard let first = bytes.next(), (97...122).contains(first),
                      let second = bytes.next(), (97...122).contains(second) else { continue }
                let prefix = Int(first - 97) * 26 + Int(second - 97)
                lengths[prefix] |= 1 << (min(32, word.count) - 1)
            }
        }
        return lengths
    }()

    private static let qwerty = ["qwertyuiop", "asdfghjkl", "zxcvbnm"].map(Array.init)

    static func adjacentKeys(_ first: Character, _ second: Character) -> Bool {
        for (i, row) in qwerty.enumerated() {
            guard let column = row.firstIndex(of: first) else { continue }
            if let other = row.firstIndex(of: second) { return abs(column - other) == 1 }
            if i > 0, let above = qwerty[i - 1].firstIndex(of: second) {
                return above == column || above == column + 1
            }
            if i + 1 < qwerty.count, let below = qwerty[i + 1].firstIndex(of: second) {
                return below == column || below == column - 1
            }
        }
        return false
    }

    private static let corrections: [String: Word] = {
        var variants: [String: Word] = [:]
        let japaneseKeys = [
            ("onegaisimasu", "お願いします"), ("onegaishimasu", "お願いします"),
            ("arigatou", "ありがとう"), ("konnichiha", "こんにちは"),
            ("nihongo", "日本語"), ("henkan", "変換"), ("nyuuryoku", "入力"),
        ]
        for (key, text) in japaneseKeys + englishWithCorrections.map({ ($0.lowercased(), $0) }) where key.count >= 4 {
            let chars = Array(key)
            for i in chars.indices {
                func record(_ value: [Character]) {
                    if value != chars { variants[String(value)] = Word(text: text, cost: 4000) }
                }
                var copy = chars
                if i > 0 {
                    copy.swapAt(i - 1, i)
                    record(copy)
                }
                if "aiueo".contains(chars[i]) {
                    copy = chars
                    copy.remove(at: i)
                    record(copy)
                    copy = chars
                    copy.insert(chars[i], at: i)
                    record(copy)
                }
                for row in qwerty {
                    guard let j = row.firstIndex(of: chars[i]) else { continue }
                    for neighbor in [j - 1, j + 1] where row.indices.contains(neighbor) {
                        copy = chars
                        copy[i] = row[neighbor]
                        record(copy)
                    }
                }
            }
        }
        return variants
    }()

    private static let japanese: [String: [String]] = {
        let rows = """
        きょう 今日 京 強 教
        あした 明日
        きのう 昨日 機能
        あさ 朝
        ひる 昼
        よる 夜
        いま 今
        ひ 日 火
        つき 月
        じかん 時間
        にほん 日本
        にほんご 日本語
        にっぽん 日本
        えいご 英語
        かんじ 漢字 感じ 幹事
        へんかん 変換 返還
        きにゅう 記入
        きんゆ 禁輸
        きんゆう 金融
        きんよう 金曜
        きんようび 金曜日
        ぶんや 分野
        ほんや 本屋
        にゅうりょく 入力
        もじ 文字
        じしょ 辞書
        かいはつ 開発
        せっけい 設計
        じっそう 実装
        ぷろぐらむ プログラム
        こーど コード
        てすと テスト
        もでる モデル
        まーじ マージ
        てんき 天気
        はれ 晴れ
        あめ 雨 飴
        はし 橋 箸 端
        ねこ 猫
        いぬ 犬
        すし 寿司
        とうきょう 東京
        きょうと 京都
        おおさか 大阪
        えき 駅
        でんしゃ 電車
        しごと 仕事
        がっこう 学校
        かいしゃ 会社
        かいぎ 会議
        せかい 世界
        わたし 私
        ぼく 僕
        なまえ 名前
        やまだ 山田
        たなか 田中
        こんにちは こんにちは
        こんばんは こんばんは
        おはよう おはよう
        ありがとう ありがとう 有難う
        ございます ございます
        よろしく よろしく 宜しく
        おねがい お願い
        おねがいします お願いします
        おつかれさま お疲れ様
        いい 良い いい
        すき 好き
        かく 書く
        かいた 書いた
        よむ 読む
        つかう 使う
        いく 行く
        いきます 行きます
        あつまる 集まる
        なおす 直す 治す
        たべる 食べる
        たべた 食べた
        する する
        した した
        しました しました
        します します
        です です
        ます ます
        さん さん
        は は 葉
        が が
        に に 二
        の の
        を を
        と と
        や や
        も も
        へ へ
        で で
        から から
        まで まで
        ね ね
        よ よ
        か か 蚊
        。 。
        、 、
        """
        return Dictionary(uniqueKeysWithValues: rows.split(separator: "\n").map {
            let fields = $0.split(separator: " ").map(String.init)
            return (fields[0], Array(fields.dropFirst()))
        })
    }()
}
