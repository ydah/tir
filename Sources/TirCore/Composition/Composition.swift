import Foundation

public enum Key: Equatable, Sendable {
    case text(String), space, enter, escape, backspace, left, right, shrink, expand
    case up, down, pageUp, pageDown, function(Int), tab, japanese, direct
    case backward, forward, start, end, forwardDelete
}

public struct Composition: Sendable {
    public static let pageSize = 9
    public static let searchLimit = 8 * pageSize
    private static let autoCommitLength = 64

    private enum Phase: Equatable {
        case direct, typing, editingKeys(Int), choosing(generatedCount: Int), suggesting, proofreading, editing(Int), converted
    }
    private enum Preview { case whole, suffix, disputedPrefix }
    private typealias PreviewSearch = (
        input: String, originalContext: String, prefix: [Segment], graph: Engine.CandidateGraph?
    )
    private typealias DeferredCandidates = (candidates: [Candidate], changedBoundaries: Bool)

    private let engine: Engine
    private let live: Bool
    private let autoCommit: Bool
    private let eagerPreviewCandidates: Bool
    private var phase = Phase.typing
    private var beforeSuggestion: (phase: Phase, paths: [Candidate], selected: Int)?
    private var beforeConversion: (paths: [Candidate], search: PreviewSearch?, deferred: DeferredCandidates?)?
    private var beforeAddress: (
        length: Int, paths: [Candidate], search: PreviewSearch?, deferred: DeferredCandidates?,
        stableCount: Int, preview: Preview, offeredPrefix: Bool
    )?
    private var paths: [Candidate] = [] {
        didSet { previewSearch = nil }
    }
    private var previewSearch: PreviewSearch?
    private var deferred: DeferredCandidates?
    private var stableCount = 0
    private var preview = Preview.whole {
        didSet { if preview == .whole { offeredPrefix = false } }
    }
    private var offeredPrefix = false
    private var lookups: Mozc.Lookups? = Mozc.Lookups()
    public var context = ""
    public var preferences: Replay.Preferences = [:]
    private var corrections: [Segment] = []
    private var beforeCorrection: (index: Int, entry: Segment?)?
    private var reverted: Segment?
    public var sessionLearning = false {
        didSet {
            if !sessionLearning {
                corrections = []
                beforeCorrection = nil
                reverted = nil
            }
        }
    }
    public private(set) var raw = ""
    public private(set) var selected = 0
    public private(set) var generation = 0

    public init(engine: Engine, live: Bool = false, autoCommit: Bool = true) {
        self.init(engine: engine, live: live, autoCommit: autoCommit, eagerPreviewCandidates: false)
    }

    package init(engine: Engine, live: Bool, autoCommit: Bool, eagerPreviewCandidates: Bool) {
        self.engine = engine
        self.live = live
        self.autoCommit = autoCommit
        self.eagerPreviewCandidates = eagerPreviewCandidates
    }

    public var isDirect: Bool { phase == .direct }
    package var isProofreading: Bool { phase == .proofreading }
    package var hasChoicesBeforeSuggestion: Bool { beforeSuggestion != nil }

    package func commitsBeforeTyping(_ key: Key) -> Bool {
        guard !lazyChoices.isEmpty, case .text(let text) = key, !text.isEmpty else { return false }
        return Self.choiceNumber(text) == nil
    }

    private static func choiceNumber(_ text: String) -> Int? {
        guard text.count == 1, let number = Int(text), (1...pageSize).contains(number) else { return nil }
        return number
    }

    private var segments: [Segment] { paths.isEmpty ? [] : paths[selected].segments }
    private mutating func stable(appending text: String = "") -> [Segment] {
        guard live else { return [] }
        let parts = segments
        // A joined clock qualifier or punctuation can still become part of a literal token.
        if let time = Engine.numericTime(raw), raw.count < Self.autoCommitLength,
           parts.first?.raw.utf8.count != time.end ||
           !raw.utf8.dropFirst(time.end).allSatisfy({ (97...122).contains($0) }) { return [] }
        if text.contains("@"), let at = raw.firstIndex(of: "@") {
            let beforeAt = raw[..<at]
            let localPart = beforeAt.reversed().prefix {
                $0.isASCII && ($0.isLetter || $0.isNumber || ".!#$%&'*+-/=?^_`{|}~".contains($0))
            }
            if !localPart.isEmpty {
                let length = beforeAt.count
                var remaining = length - localPart.count
                let preceding = parts.prefix { part in
                    let length = part.raw.count
                    guard length <= remaining else { return false }
                    remaining -= length
                    return true
                }
                if remaining == 0 {
                    if text.first == "@", length == raw.count - text.count, preceding.count < parts.count {
                        beforeAddress = (length, paths, previewSearch, deferred, stableCount, preview, offeredPrefix)
                    }
                    return Array(preceding)
                }
            }
        }
        if engine.hasUserEntries, raw.count < Self.autoCommitLength,
           engine.startsWithRegisteredIdentifier(raw) { return [] }
        if stableCount > 0, let file = engine.previewIdentifier(in: raw, includingIncomplete: false) {
            var start = 0
            let fixed = parts.prefix(stableCount)
            for i in fixed.indices {
                let part = fixed[i]
                let end = start + part.raw.count
                if file.overlaps(start..<end), start..<end != file || part.raw != part.text {
                    var offset = start
                    if !fixed[i...].contains(where: { part in
                        let range = offset..<(offset + part.raw.count)
                        offset = range.upperBound
                        if preferences[part.raw]?[part.text] != nil || corrections.contains(part) { return true }
                        let coversFile = range.lowerBound <= file.lowerBound && range.upperBound >= file.upperBound
                        return (coversFile || !file.overlaps(range))
                            && engine.registeredWords(for: part.raw).contains(part.text)
                    }) {
                        return Array(fixed.prefix(i))
                    }
                    break
                }
                start = end
            }
        }
        let smallKana = "ぁぃぅぇぉゃゅょゎァィゥェォャュョヮ"
        func endsInKana(_ raw: String) -> Bool {
            guard let scalar = raw.last?.unicodeScalars.first else { return false }
            return (0x3041...0x3096).contains(scalar.value) || (0x30A1...0x30FA).contains(scalar.value)
        }
        if Engine.hasProductSentenceBoundary(parts), raw.count < Engine.conversionLimit { return [] }
        var editableWords = 2
        var boundary = parts.endIndex
        var unfinishedPair = parts.endIndex
        for i in parts.indices.dropFirst(stableCount).reversed() {
            let part = parts[i]
            if deferred?.changedBoundaries != true, i > stableCount, part.raw.utf8.count == 3,
               smallKana.contains(part.raw), endsInKana(parts[i - 1].raw) {
                if i + 1 == parts.endIndex { unfinishedPair = i - 1 }
                continue
            }
            if i == unfinishedPair {
                boundary = i
                continue
            }
            if part.text == "ー" || Engine.isParticle(part.text) { continue }
            if i + 1 == parts.endIndex, i > stableCount, part.raw == part.text,
               ["?", "!", "？", "！"].contains(part.text), parts[i - 1].text.contains(where: \.isLetter),
               raw.count < Self.autoCommitLength { continue }
            if i + 1 == parts.endIndex, deferred?.changedBoundaries != true {
                let unfinishedKana = part.text == "っ" || part.text == "ッ" ||
                    (part.raw.utf8.count == 3 && endsInKana(part.raw)
                    && (text.first.map { smallKana.contains($0) } ?? true))
                if unfinishedKana {
                    boundary = i
                    continue
                }
            }
            if i > parts.startIndex, ["て", "ま", "まし", "ます", "ませ"].contains(part.text),
               part.text != "て" || i + 1 == parts.endIndex,
               !Self.isEnglish(parts[i - 1]), !Engine.isParticle(parts[i - 1].text) { continue }
            // shortcut: group written stems like 読ん with だ, use verb metadata for kana-only stems.
            if i > stableCount, part.text == "だ", parts[i - 1].text.last == "ん",
               parts[i - 1].text.dropLast().last?.unicodeScalars.first?.properties.isIdeographic == true { continue }
            if i + 2 == parts.endIndex, part.raw.utf8.count == 1, part.text.count == 1,
               part.raw != part.text, parts[i + 1].raw == parts[i + 1].text,
               Self.isEnglish(parts[i + 1]), !Engine.isPreviewFragment(parts[i + 1]),
               part.text == engine.reading(part.raw) {
                boundary = i
                continue
            }
            if Engine.isPreviewFragment(part) {
                let unfinished = i + 1 == parts.endIndex && deferred?.changedBoundaries != true
                    && part.raw == part.text && engine.isIncompleteMora(part.raw)
                if boundary == parts.endIndex && !unfinished { editableWords -= 1 }
            } else if editableWords == 0 {
                let end = stableBoundary(in: parts, after: i, before: boundary, appending: text)
                // shortcut: keep た searchable after written っ stems, use POS metadata for other endings.
                if end > stableCount, end >= 2, parts[end - 1].text == "た",
                   parts[end - 2].text.utf8.count > 3, parts[end - 2].text.last == "っ" {
                    return Array(parts.prefix(end - 1))
                }
                return Array(parts.prefix(end))
            } else {
                editableWords -= 1
            }
            boundary = i
        }
        return Array(parts.prefix(stableCount))
    }

    private mutating func stableBoundary(in parts: [Segment], after word: Int, before boundary: Int, appending text: String) -> Int {
        if let file = engine.previewIdentifier(in: raw) {
            var start = 0
            for i in parts.indices.prefix(boundary) {
                let end = start + parts[i].raw.count
                if i >= stableCount, file.overlaps(start..<end),
                   start..<end != file || parts[i].raw != parts[i].text { return i }
                start = end
            }
        }
        let offset = parts.prefix(stableCount).reduce(0) { $0 + $1.raw.count }
        let first = parts[stableCount]
        if deferred?.changedBoundaries != true || (Self.isEnglish(first) && !Engine.isPreviewFragment(first)),
           let letter = first.raw.first, letter.isASCII, letter.isLetter,
           Engine.isPreviewEnglishWord(raw.dropFirst(offset)) {
            return stableCount
        }
        if word > parts.startIndex, parts[word].text == "出", Self.isEnglish(parts[word - 1]),
           engine.reading(parts[word].raw) == "で" {
            return word
        }
        if word + 1 < boundary, Self.isEnglish(parts[word]), Engine.isParticle(parts[word + 1].text) {
            return word + 1
        }
        let clueWord = if word + 1 == boundary, word >= 2, Engine.isParticle(parts[word - 1].text),
                          Usage.modifiers.contains(engine.reading(parts[word].raw)) {
            word - 2
        } else {
            word
        }
        if clueWord + 1 < boundary, parts[clueWord + 1].text.count == 1,
           let particle = parts[clueWord + 1].text.first, Usage.modifierParticles.contains(particle),
           let choices = Usage.byReading[engine.reading(parts[clueWord].raw)]?.filter({
               $0.right[particle] != nil && (clueWord != word || $0.text != parts[clueWord].text)
           }), !choices.isEmpty {
            let tail = engine.reading(parts[(clueWord + 2)...].map(\.raw).joined(), final: false)
            let remainder = tail.reversed().prefix { $0.isASCII && $0.isLetter }
            if remainder.isEmpty || engine.isIncompleteMora(String(remainder.reversed())),
               Usage.hasPendingRightClue(tail.dropLast(remainder.count), particle: particle, choices: choices) {
                return max(stableCount, clueWord)
            }
        }
        let belowCommitLimit = raw.count < Self.autoCommitLength
        let canHoldPrefix = { [engine, preferences, corrections] (prefix: ArraySlice<Segment>) in
            belowCommitLimit && !prefix.contains { part in
                preferences[part.raw]?[part.text] != nil || corrections.contains(part)
                    || engine.registeredWords(for: part.raw).contains(part.text)
            }
        }
        if stableCount == 0, belowCommitLimit, parts.count >= 2,
           engine.hasPastNarrativePrefix(first, following: parts[1]),
           !parts.contains(where: { $0.text.last.map { "。！？".contains($0) } == true }),
           canHoldPrefix(parts[..<boundary]) {
            return 0
        }
        let productStart = word == 0 ? 0 : parts[..<word].lastIndex { $0.text == "。" }.map { $0 + 1 }
        if let productStart, productStart >= stableCount {
            let productOffset = parts[..<productStart].reduce(0) { $0 + $1.raw.count }
            let suffix = raw.dropFirst(productOffset)
            let startsProduct = productStart > 0 && (Engine.isPreviewProductPrefix(suffix)
                || (word == productStart && !Self.isEnglish(parts[word])
                    && engine.joinsPreviewProductName(parts[word].raw, in: suffix)))
            let joinsProduct = deferred?.changedBoundaries != true && word == productStart && boundary == word + 1
                && engine.joinsPreviewProductName(parts[word].raw + parts[boundary].raw, in: suffix)
            if (startsProduct || joinsProduct), canHoldPrefix(parts[productStart...boundary]) {
                return productStart
            }
        }
        if deferred?.changedBoundaries != true {
            if let nasal = engine.previewNasalBoundary(in: raw.dropFirst(offset), segments: parts[stableCount...],
                                                      before: boundary, lookups: &lookups,
                                                      canHoldDoubledNasal: canHoldPrefix) {
                return nasal
            }
            let tail = parts[boundary...]
            if boundary == word + 1, (2...3).contains(tail.count) {
                let stem = parts[word]
                if tail.count == 2, let choices = Usage.byReading[engine.reading(stem.raw)],
                   preferences[stem.raw] == nil, preferences[raw] == nil,
                   !corrections.contains(where: { $0.raw == stem.raw || $0.raw == raw }) {
                    let following = engine.reading(tail[boundary].raw + tail[boundary + 1].raw + text,
                                                   final: !text.isEmpty)
                    if let first = following.first, !Engine.isParticle(String(first)),
                       choices.contains(where: { choice in
                           guard !choice.requireBoth, choice.text != stem.text,
                                 let clues = choice.right[first] else { return false }
                           if !text.isEmpty { return clues.contains(following) }
                           let kana = following.prefix { !$0.isASCII }
                           let remainder = following[kana.endIndex...]
                           return (remainder.isEmpty || engine.isIncompleteMora(String(remainder)))
                               && clues.contains { $0.dropLast() == kana }
                       }) {
                        return word
                    }
                }
                let fragments = tail.dropLast(tail.last.map(Engine.isPreviewFragment) == true ? 1 : 0)
                let pending = fragments.count == 2 && fragments.last?.text.last == "っ" &&
                    stem.text == engine.reading(stem.raw)
                if pending || (tail.count == 2 && tail.contains { part in
                    part.text.unicodeScalars.contains { $0.properties.isIdeographic }
                }) {
                    if engine.joinsPreviewWord(tail.map(\.raw).joined(), stem: stem.raw, appending: text,
                                               allowPrefix: pending, lookups: &lookups) {
                        return word
                    }
                }
            } else if tail.count == 2, boundary == word + 2, Engine.isParticle(parts[word + 1].text),
                      engine.joinsPreviewWord(tail.map(\.raw).joined(), appending: text, lookups: &lookups) {
                return stableCount
            }
        }
        return boundary
    }

    public var choices: [String] { Array(lazyChoices) }
    package var pageCount: Int { (lazyChoices.count + Self.pageSize - 1) / Self.pageSize }

    package var lazyChoices: LazyMapSequence<[Candidate], String> {
        switch phase {
        case .direct, .typing, .editingKeys: [].lazy.map(\.text)
        case .choosing, .suggesting, .proofreading, .converted: paths.lazy.map(\.text)
        case .editing(let i): paths.lazy.map { $0.segments[i].text }
        }
    }

    public var highlight: NSRange? {
        switch phase {
        case .direct, .typing, .editingKeys: return nil
        case .choosing, .suggesting, .proofreading, .converted: return NSRange(location: 0, length: marked.utf16.count)
        case .editing(let i):
            let start = segments.prefix(i).reduce(0) { $0 + $1.text.utf16.count }
            return NSRange(location: start, length: segments[i].text.utf16.count)
        }
    }

    public var editCaret: Int? {
        guard case .editingKeys(let offset) = phase else { return nil }
        return raw.prefix(offset).utf16.count
    }

    public var marked: String {
        if case .editingKeys = phase { return raw }
        return display(final: false)
    }

    package var finalizedText: String { display(final: true) }

    public var candidates: [Candidate] {
        guard let search = previewSearch else { return paths }
        let results: [Candidate]
        if let graph = search.graph {
            results = engine.candidates(graph, limit: Self.pageSize)
        } else {
            var cachedLookups = lookups
            results = engine.candidates(search.input, context: search.originalContext, limit: Self.pageSize,
                                        after: search.prefix.last, lookups: &cachedLookups)
        }
        return results.isEmpty ? paths : Self.prepending(search.prefix, to: results)
    }

    private func display(final: Bool) -> String {
        guard !paths.isEmpty else { return "" }
        if phase != .typing || live { return paths[selected].text }
        if segments.contains(where: Self.isEnglish) {
            return segments.enumerated().map { i, part in
                Self.isEnglish(part) ? part.text : engine.reading(part.raw, final: final || i < segments.count - 1)
            }.joined()
        }
        return engine.reading(raw, final: final)
    }

    private static func isEnglish(_ segment: Segment) -> Bool {
        segment.text.utf8.allSatisfy { $0 < 128 } && segment.text.contains(where: \.isLetter)
    }

    private var hasEnglishPunctuation: Bool {
        (raw.last == "." || raw.last == ",")
            && segments.last.map { Self.isEnglish($0) && $0.text.last == raw.last } == true
    }

    private var endsWithEnglish: Bool {
        guard let tail = segments.last, Self.isEnglish(tail) else { return false }
        return segments.dropLast().allSatisfy { $0.text.allSatisfy(\.isASCII) }
    }

    public mutating func reset() {
        generation &+= 1
        reverted = nil
        beforeSuggestion = nil
        beforeConversion = nil
        beforeAddress = nil
        raw = ""
        paths = []
        deferred = nil
        stableCount = 0
        preview = .whole
        lookups = Mozc.Lookups()
        selected = 0
        if !isDirect { phase = .typing }
    }

    package mutating func discardPersonalization() -> Bool {
        context = ""
        preferences = [:]
        sessionLearning = false
        generation &+= 1
        beforeSuggestion = nil
        beforeConversion = nil
        beforeAddress = nil
        deferred = nil
        lookups = Mozc.Lookups()
        guard phase == .typing, !raw.isEmpty else { return false }
        stableCount = 0
        preview = .whole
        refreshEditedKeys()
        return true
    }

    public mutating func restore(_ input: String, undo: Bool = true) {
        reset()
        guard !input.isEmpty else { return }
        if undo, corrections.last?.raw == input, let beforeCorrection {
            reverted = corrections.removeLast()
            if let entry = beforeCorrection.entry { corrections.insert(entry, at: beforeCorrection.index) }
        }
        beforeCorrection = nil
        raw = input
        paths = ranked(input)
        if undo { choose() } else { phase = .suggesting }
    }

    package mutating func proofread(_ original: String, suggestions: [String]) -> Bool {
        guard !original.isEmpty, suggestions.contains(where: { !$0.isEmpty && $0 != original }) else { return false }
        reset()
        beforeCorrection = nil
        raw = original
        suggest(suggestions, generation: generation)
        phase = .proofreading
        return true
    }

    public mutating func cancelRestore() {
        if let reverted { remember(reverted) }
        reset()
    }

    private mutating func remember(_ choice: Segment) {
        let existing = corrections.firstIndex { $0.raw == choice.raw }
        let index = existing ?? (corrections.count == 32 ? 0 : corrections.endIndex)
        let entry = index == corrections.endIndex ? nil : corrections.remove(at: index)
        beforeCorrection = (index, entry)
        corrections.append(choice)
    }

    private func prioritize(_ candidates: [Candidate], for input: String, afterPrefix: Bool = false) -> [Candidate] {
        let ordered = Replay.ranked(candidates, raw: input, preferences: preferences, afterPrefix: afterPrefix)
        return input == raw ? promoted(ordered) : ordered
    }

    private func promoted(_ candidates: [Candidate]) -> [Candidate] {
        guard let choice = corrections.last(where: { $0.raw == raw }),
              let index = candidates.firstIndex(where: { $0.text == choice.text }), index > 0 else { return candidates }
        var result = candidates
        result.insert(result.remove(at: index), at: 0)
        return result
    }

    private func canReplaceReadingFallback(_ candidate: Candidate) -> Bool {
        engine.isReadingFallback(candidate) && preferences[raw]?[candidate.text] == nil
            && !corrections.contains { $0.raw == raw && $0.text == candidate.text }
    }

    private func hasLearnedPreference(for candidate: Candidate) -> Bool {
        (preferences[raw]?[candidate.text] ?? 0) > 0
            || candidate.segments.contains { (preferences[$0.raw]?[$0.text] ?? 0) > 0 }
            || corrections.contains { $0.raw == raw && $0.text == candidate.text }
    }

    private mutating func promoteReadingConversion() {
        guard live, let fallback = paths.first, canReplaceReadingFallback(fallback),
              let index = paths.firstIndex(where: { $0.segments.count > 1 }) else { return }
        let parts = paths[index].segments
        let wordIndex = ["お", "ご"].contains(parts[0].text) ? 1 : 0
        guard parts.count > wordIndex + 2, Engine.isParticle(parts[wordIndex + 1].text) else { return }
        let word = parts[wordIndex]
        let reading = engine.reading(word.raw)
        guard reading.count > 1, word.text.unicodeScalars.contains(where: { $0.properties.isIdeographic })
        else { return }

        let prefix = parts.prefix(wordIndex).map(\.text).joined()
        let suffix = parts.dropFirst(wordIndex + 1).map(\.text).joined()
        guard prefix + reading + suffix == fallback.text else { return }
        paths.insert(paths.remove(at: index), at: 0)
    }

    private mutating func ranked(_ input: String, context: String? = nil, limit: Int = Self.pageSize,
                                 graph: Engine.CandidateGraph? = nil, after preceding: Segment? = nil) -> [Candidate] {
        let context = context ?? self.context
        let results = if let graph {
            engine.candidates(graph, limit: limit)
        } else {
            engine.candidates(input, context: context, limit: limit, after: preceding, lookups: &lookups)
        }
        if results.isEmpty {
            return [Candidate(segments: [Segment(raw: input, text: engine.reading(input))], cost: 0)]
        }
        guard input == raw, results.count == Self.pageSize else {
            return prioritize(results, for: input, afterPrefix: preceding != nil)
        }
        func searchMore() -> [Candidate] {
            engine.candidates(input, context: context, limit: Self.searchLimit, after: preceding, lookups: &lookups)
        }
        let choices: [Candidate]
        if let choice = corrections.last(where: { $0.raw == input }),
           !results.contains(where: { $0.text == choice.text }) {
            choices = searchMore()
        } else {
            choices = Replay.includingWholePreferences(results, raw: input, preferences: preferences, search: searchMore)
        }
        let ordered = prioritize(choices, for: input)
        return ordered.count > limit ? Array(ordered.prefix(limit)) : ordered
    }

    private static func prepending(_ prefix: [Segment], to candidates: [Candidate]) -> [Candidate] {
        guard !prefix.isEmpty else { return candidates }
        return candidates.map { Candidate(segments: prefix + $0.segments, cost: $0.cost) }
    }

    private mutating func refreshPreview(_ input: String, prefix: [Segment] = [], context: String? = nil) {
        let defersCandidates = !eagerPreviewCandidates && preferences.isEmpty && corrections.isEmpty
        let preceding = prefix.reduce(into: context ?? self.context) { $0 += $1.text }
        previewSearch = nil
        let graph = defersCandidates && input.count <= Self.autoCommitLength
            ? engine.candidateGraph(input, context: preceding, after: prefix.last, lookups: &lookups) : nil
        let results = ranked(input, context: preceding, limit: defersCandidates ? 1 : Self.pageSize,
                             graph: graph, after: prefix.last)
        paths = prefix.isEmpty ? results : promoted(Self.prepending(prefix, to: results))
        if defersCandidates { previewSearch = (input, preceding, prefix, graph) }
    }

    private mutating func appendEnglishPunctuation(_ punctuation: String) -> Bool {
        guard let last = segments.last, Self.isEnglish(last) else { return false }
        if last.raw == "z", last.text == "z", let first = punctuation.first, engine.hasRomajiPair("z", first) {
            let prefix = segments.dropLast()
            guard let previous = prefix.last else { return false }
            // shortcut: infer Japanese from script, vowel boundaries, and particles, revisit with lexical language information.
            if let word = prefix.last(where: { !Engine.isParticle($0.text) }) {
                let scalars = word.text.unicodeScalars
                if scalars.lazy.filter(\.properties.isIdeographic).prefix(2).count == 2 { return false }
                let letters = raw.dropLast(punctuation.count + 1)
                let hiragana = scalars.allSatisfy { (0x3041...0x3096).contains($0.value) }
                let plainRomaji = letters.utf8.allSatisfy { (97...122).contains($0) }
                    && !Engine.isPreviewEnglishWord(raw.dropLast(punctuation.count))
                let shortKana = plainRomaji && hiragana && prefix.count == 1
                    && word.raw.utf8.count >= 3 && word.text.count >= 2
                    && word.raw.suffix(2).allSatisfy { "aiueo".contains($0) }
                    && word.text == engine.reading(word.raw)
                let withParticle = plainRomaji && Engine.isParticle(previous.text)
                    && scalars.contains(where: \.properties.isIdeographic)
                    && (prefix.count == 2 || prefix.dropLast().contains { Engine.isParticle($0.text) })
                if (hiragana && word.text.count >= 4) || shortKana || withParticle,
                   prefix.allSatisfy({ $0.text.contains { $0.isLetter && !$0.isASCII } }),
                   live || engine.reading(String(letters)) ==
                       prefix.map({ engine.reading($0.raw) }).joined() { return false }
            }
        }
        let tail = Segment(raw: last.raw + punctuation, text: last.text + punctuation)
        paths = [Candidate(segments: segments.dropLast() + [tail], cost: 0)]
        return true
    }

    private mutating func refreshEditedKeys() {
        let trailing = raw.reversed().prefix(while: { $0 == "." || $0 == "," }).count
        if trailing > 0, trailing < raw.count {
            refreshPreview(String(raw.dropLast(trailing)))
            if appendEnglishPunctuation(String(raw.suffix(trailing))) { return }
        }
        refreshPreview(raw)
    }

    private mutating func saveTypingPreview() {
        if phase == .typing { beforeConversion = (paths, previewSearch, deferred) }
    }

    private func stableRevision(in candidates: [Candidate], fixed: [Segment]) -> Int? {
        guard !fixed.isEmpty, context.isEmpty, preferences.isEmpty, corrections.isEmpty, !engine.hasUserEntries,
              candidates.count > 1, candidates[0].cost < candidates[1].cost else { return nil }
        let current = segments
        let best = candidates[0]
        guard best.segments.count == current.count,
              let index = fixed.indices.first(where: { fixed[$0] != best.segments[$0] }),
              best.segments[index].raw == fixed[index].raw,
              best.segments[(index + 1)...] == current[(index + 1)...] else { return nil }

        let reading = engine.reading(fixed[index].raw)
        let before = fixed[index].text, after = best.segments[index].text
        let word = before == reading ? after : before
        func kana(_ scalar: Unicode.Scalar) -> Bool { (0x3041...0x3096).contains(scalar.value) || scalar == "ー" }
        guard before == reading || after == reading, !reading.isEmpty, reading.unicodeScalars.allSatisfy(kana),
              word.unicodeScalars.contains(where: { $0.properties.isIdeographic }),
              word.unicodeScalars.allSatisfy({ kana($0) || $0.properties.isIdeographic }) else { return nil }

        let shown = marked
        guard let prior = candidates.first(where: { $0.text == shown }), prior.segments == current,
              Int128(prior.cost) - Int128(best.cost) >= 2 * Int128(Replay.wholeChoiceBonus),
              zip(candidates, candidates.dropFirst()).allSatisfy({ $0.cost <= $1.cost }) else { return nil }
        return index
    }

    public mutating func offer(_ candidates: [Candidate], generation: Int, rerankingPreview: Bool = false) {
        guard generation == self.generation, phase == .typing, !raw.isEmpty else { return }
        let valid = candidates.filter {
            $0.segments.map(\.raw).joined() == raw && !$0.text.isEmpty
        }
        guard !valid.isEmpty else { return }
        let firstSearch = deferred == nil && !rerankingPreview
        if !live || !rerankingPreview { deferred = (valid, deferred?.changedBoundaries ?? false) }
        if live {
            var fixed = stable()
            if firstSearch, let index = stableRevision(in: valid, fixed: fixed) {
                fixed[index] = valid[0].segments[index]
            }
            let preview = valid.filter { $0.segments.starts(with: fixed) }
            guard !preview.isEmpty else { return }
            var ranked = prioritize(preview, for: raw)
            if !rerankingPreview {
                let current = marked
                let offered = ranked[0]
                if hasEnglishPunctuation, offered.text.last != raw.last, !hasLearnedPreference(for: offered),
                   let last = offered.segments.last, !engine.registeredWords(for: last.raw).contains(last.text) { return }
                if offered.text != current, prioritize(valid, for: raw)[0].text == current { return }
                if !offered.segments.elementsEqual(segments, by: { $0.raw == $1.raw }) {
                    if preferences.isEmpty, corrections.isEmpty, !engine.hasUserEntries,
                       offered.text != current, offered.segments.count == segments.count,
                       let (before, after) = zip(segments, offered.segments).first(where: { $0.raw != $1.raw }),
                       before.raw.hasPrefix(after.raw),
                       before.text.unicodeScalars.filter(\.properties.isIdeographic).count > 1,
                       ranked.contains(where: { $0.text == current }) { return }
                    deferred?.changedBoundaries = true
                }
            }
            if rerankingPreview, self.preview == .whole, deferred == nil, preview.count < valid.count {
                let retained = Set(ranked.lazy.map(\.text))
                ranked += self.candidates.filter { !$0.segments.starts(with: fixed) && !retained.contains($0.text) }
            }
            stableCount = fixed.count
            paths = ranked
        }
    }

    public mutating func suggest(_ texts: [String], generation: Int) {
        guard generation == self.generation, !raw.isEmpty, editCaret == nil, !isProofreading else { return }
        let alternatives = texts.filter { !$0.isEmpty }
        guard !alternatives.isEmpty else { return }
        switch phase {
        case .typing: saveTypingPreview()
        case .choosing, .editing, .converted: beforeSuggestion = (phase, paths, selected)
        default: break
        }
        deferred = nil
        paths = alternatives.map { Candidate(segments: [Segment(raw: raw, text: $0)], cost: 0) }
        selected = 0
        phase = .suggesting
    }

    public mutating func extend(_ candidates: [Candidate], generation: Int) {
        guard self.generation == generation, paths.count >= Self.pageSize, selected == 0 else { return }
        switch phase {
        case .choosing, .suggesting, .converted: break
        default: return
        }
        var seen = Set(lazyChoices)
        for candidate in candidates where !candidate.text.isEmpty &&
            candidate.segments.map(\.raw).joined() == raw && seen.insert(candidate.text).inserted {
            paths.append(candidate)
        }
    }

    private mutating func rankedWholePreview() -> (candidates: [Candidate], preferred: Bool)? {
        let registered = engine.registeredWords(for: raw)
        let preference = preferences[raw]
        let correction = corrections.last(where: { $0.raw == raw })?.text
        guard !registered.isEmpty || correction != nil || preference?.values.contains(where: { $0 > 0 }) == true
        else { return nil }

        let candidates = ranked(raw)
        let best = candidates[0]
        let text = best.text
        let learned = (text != raw || !text.allSatisfy(\.isASCII))
            && (text == correction || (preference?[text] ?? 0) > 0)
        return (candidates, learned || (best.segments.count == 1 && registered.contains(text)))
    }

    private mutating func canCommitPrefix(
        _ fixed: [Segment], offset: Int, suffix: String, whole: [Candidate]?
    ) -> Bool {
        guard preview != .disputedPrefix else { return false }
        if let last = engine.reading(suffix, final: false).last, last.isASCII && last.isLetter { return false }
        let whole = whole ?? ranked(raw)
        var best = whole[0]
        if canReplaceReadingFallback(best), let segmented = whole.first(where: { $0.segments.count > 1 }) {
            best = segmented
        }
        var text = ""
        var consumed = 0
        for segment in best.segments {
            consumed += segment.raw.count
            text += segment.text
            if consumed >= offset { break }
        }
        if consumed == offset && text == fixed.map(\.text).joined() { return true }
        preview = .disputedPrefix
        return false
    }

    private mutating func refresh(appending text: String = "") -> String {
        let fixed = stable(appending: text)
        let offset = fixed.reduce(0) { $0 + $1.raw.count }
        let suffix = String(raw.dropFirst(offset))
        selected = 0
        phase = .typing
        guard !fixed.isEmpty, !suffix.isEmpty else {
            stableCount = 0
            preview = .whole
            if raw.isEmpty { paths = [] }
            else { refreshPreview(raw) }
            return ""
        }

        let length = raw.count
        let shouldAutoCommit = autoCommit && length >= Self.autoCommitLength
        let atLimit = length >= Engine.conversionLimit
        let canRestoreWhole = !atLimit && (engine.hasUserEntries || !preferences.isEmpty || !corrections.isEmpty)
        var offeredBoundary = false
        if !atLimit, canRestoreWhole || (shouldAutoCommit && preview == .whole),
           let deferred, deferred.changedBoundaries, let offered = deferred.candidates.first?.segments {
            let previous = offered.map(\.raw).joined()
            let original = engine.candidates(previous, context: context, limit: 1, lookups: &lookups).first
            offeredBoundary = original?.segments.elementsEqual(offered, by: { $0.raw == $1.raw }) != true
        }
        offeredPrefix = offeredPrefix || (canRestoreWhole && offeredBoundary)
        let whole = canRestoreWhole && !offeredPrefix ? rankedWholePreview() : nil
        if let whole, whole.preferred {
            stableCount = 0
            preview = .whole
            paths = whole.candidates
            return ""
        }
        let forced = atLimit || (preview == .whole && offeredBoundary)
        if shouldAutoCommit,
           forced || canCommitPrefix(fixed, offset: offset, suffix: suffix, whole: whole?.candidates) {
            beforeCorrection = nil
            beforeAddress = nil
            stableCount = 0
            preview = .whole
            raw = suffix
            lookups = Mozc.Lookups()
            let committed = fixed.map(\.text).joined()
            refreshPreview(suffix, context: String((context + committed).suffix(48)))
            return committed
        }
        stableCount = fixed.count
        if preview == .whole { preview = .suffix }
        refreshPreview(suffix, prefix: fixed)
        return ""
    }

    @discardableResult
    public mutating func handle(_ key: Key) -> String? {
        if key == .pageUp || key == .pageDown, phase == .typing || phase == .direct { return nil }
        generation &+= 1
        var restoredDeferred: DeferredCandidates?
        defer { deferred = restoredDeferred }
        if isProofreading {
            switch key {
            case .escape, .backspace:
                let original = raw
                reset()
                return original
            case .left, .right, .shrink, .expand, .function:
                return ""
            default: break
            }
        }
        if case .editingKeys(let offset) = phase {
            switch key {
            case .enter, .direct, .japanese, .space, .up, .down, .escape:
                phase = .typing
                refreshEditedKeys()
                if key == .escape { return "" }
            case .tab, .function: break
            default: return editKeys(key, at: offset)
            }
        }
        if key == .direct || key == .japanese {
            let result = isProofreading ? raw : finalizedText
            if !result.isEmpty { beforeCorrection = nil }
            reset()
            phase = key == .direct ? .direct : .typing
            return result
        }
        guard !isDirect else { return nil }
        if case .text(let text) = key {
            guard !text.isEmpty else { return nil }
            var committed = ""
            if phase != .typing {
                if let n = Self.choiceNumber(text) {
                    let index = selected / Self.pageSize * Self.pageSize + n - 1
                    guard paths.indices.contains(index) else { return "" }
                    selected = index
                    return commit()
                }
                committed = commit()
                beforeCorrection = nil
            }
            raw += text
            if text == "." || text == ",", appendEnglishPunctuation(text) { return committed }
            return committed + refresh(appending: text)
        }
        guard !raw.isEmpty else { return nil }
        switch key {
        case .backward, .start:
            guard phase == .typing else { return nil }
            beforeAddress = nil
            paths = []
            stableCount = 0
            preview = .whole
            phase = .editingKeys(key == .start ? 0 : raw.count - 1)
        case .forward, .end, .forwardDelete: return nil
        case .enter: return commit()
        case .escape, .backspace:
            if let previous = beforeSuggestion {
                phase = previous.phase
                paths = previous.paths
                selected = previous.selected
                beforeSuggestion = nil
            } else if phase != .typing {
                phase = .typing
                selected = 0
                if let previous = beforeConversion {
                    paths = previous.paths
                    previewSearch = previous.search
                    restoredDeferred = previous.deferred
                    beforeConversion = nil
                } else {
                    stableCount = 0
                    preview = .whole
                    refreshEditedKeys()
                }
            } else if key == .escape {
                reset()
            } else {
                raw.removeLast()
                if let previous = beforeAddress, raw.count == previous.length {
                    beforeAddress = nil
                    paths = previous.paths
                    previewSearch = previous.search
                    restoredDeferred = previous.deferred
                    stableCount = previous.stableCount
                    preview = previous.preview
                    offeredPrefix = previous.offeredPrefix
                    return ""
                }
                if raw.isEmpty { lookups = Mozc.Lookups() }
                return refresh()
            }
        case .space, .up, .down:
            let englishPunctuation = phase == .typing && hasEnglishPunctuation
            let commitMarked = phase == .typing ? preview == .whole && !englishPunctuation
                : paths.count == 1 && marked == raw
            if key == .space, commitMarked, endsWithEnglish { return commit() + " " }
            if phase == .typing {
                saveTypingPreview()
                let heldPreview = preview != .whole || englishPunctuation ? paths.first : nil
                if let deferred {
                    paths = prioritize(deferred.candidates, for: raw)
                } else if heldPreview != nil {
                    paths = ranked(raw)
                } else if previewSearch != nil {
                    paths = candidates
                }
                if let heldPreview, let first = paths.first {
                    let index = paths.firstIndex { $0.text == heldPreview.text }
                    let literalCandidate = index != 0 && first.segments == [Segment(raw: raw, text: raw)]
                        && !heldPreview.text.allSatisfy(\.isASCII)
                    let keepLiteralWord = literalCandidate && !englishPunctuation
                        && engine.hasLiteralWord(raw, cost: first.cost, lookups: &lookups)
                    if englishPunctuation || (literalCandidate && !keepLiteralWord), !hasLearnedPreference(for: first) {
                        let retained = index.map { paths.remove(at: $0) } ?? heldPreview
                        paths.insert(retained, at: 0)
                    } else if (deferred == nil && index == nil) ||
                                (keepLiteralWord && (index ?? Self.pageSize) >= Self.pageSize) {
                        let retained = index.map { paths.remove(at: $0) } ?? heldPreview
                        paths.insert(retained, at: min(paths.count, Self.pageSize - 1))
                        paths = promoted(paths)
                    }
                }
                if key == .space, heldPreview != nil, endsWithEnglish { return commit() + " " }
                promoteReadingConversion()
                choose()
            } else {
                selected = (selected + (key == .up ? -1 : 1) + paths.count) % paths.count
            }
        case .pageUp, .pageDown:
            let pages = pageCount
            let page = selected / Self.pageSize
            selected = (page + (key == .pageUp ? -1 : 1) + pages) % pages * Self.pageSize
        case .tab:
            guard phase == .typing || editCaret != nil, let completion = engine.completion(raw) else { return nil }
            beforeCorrection = nil
            reset()
            return completion
        case .left, .right, .shrink, .expand:
            var i = 0
            if case .editing(let index) = phase { i = index }
            if key == .left { i = max(0, i - 1) }
            if key == .right { i = min(segments.count - 1, i + 1) }
            if key == .shrink || key == .expand {
                resize(i, expand: key == .expand)
            } else {
                edit(i, in: segments)
            }
        case .function(let n):
            guard (6...10).contains(n) else { return nil }
            saveTypingPreview()
            beforeSuggestion = nil
            if case .editing(let i) = phase {
                var parts = segments
                parts[i] = converted(parts[i].raw, function: n)
                paths = [Candidate(segments: parts, cost: 0)]
            } else {
                paths = [Candidate(segments: [converted(raw, function: n)], cost: 0)]
                phase = .converted
            }
            selected = 0
        case .text, .direct, .japanese: return nil
        }
        return ""
    }

    private mutating func editKeys(_ key: Key, at offset: Int) -> String? {
        var cursor = offset
        switch key {
        case .left, .backward: cursor = max(0, offset - 1)
        case .right, .forward: cursor = min(raw.count, offset + 1)
        case .start: cursor = 0
        case .end: cursor = raw.count
        case .text(let text):
            guard !text.isEmpty else { return nil }
            let prefix = String(raw.prefix(offset)) + text
            raw = prefix + raw.dropFirst(offset)
            cursor = prefix.count
        case .backspace, .forwardDelete:
            if key == .backspace { cursor -= 1 }
            guard (0..<raw.count).contains(cursor) else { return "" }
            raw.remove(at: raw.index(raw.startIndex, offsetBy: cursor))
        default: return nil
        }
        if raw.isEmpty { reset() }
        else { phase = .editingKeys(cursor) }
        return ""
    }

    private static let symbolChoices = [
        "やじるし": ["→", "←", "↑", "↓", "⇒", "⇔"],
        "ほし": ["☆", "★"],
        "こめじるし": ["※"],
        "ちぇっく": ["✓", "☑"],
        "はーと": ["♡", "♥"],
        "まる": ["○", "●", "◎"],
        "さんかく": ["△", "▲", "▽", "▼"],
        "えもじ": ["😊", "👍", "🎉", "🙇", "👏"],
        "えがお": ["😊"],
        "いいね": ["👍"],
        "おじぎ": ["🙇"],
        "はくしゅ": ["👏"],
    ]

    private mutating func ambiguousFileChoice() -> String? {
        guard raw.utf8.dropLast().contains(UInt8(ascii: ".")), raw.count <= Engine.conversionLimit,
              engine.fileRange(in: raw, mode: .conversion) == nil else { return nil }
        if raw.last == "." {
            let clause = String(raw.dropLast())
            if let file = engine.fileRange(in: clause, mode: .conversion),
               let candidate = ranked(clause).first(where: { $0.segments.first?.raw.count == file.upperBound }) {
                return candidate.text + engine.reading(".")
            }
        }
        guard let parts = paths.first?.segments,
              let dot = parts.firstIndex(of: Segment(raw: ".", text: "。")),
              dot + 1 < parts.count else { return nil }
        let punctuation = raw.reversed().prefix(while: { ".,。、".contains($0) }).count
        let token = String(raw.dropLast(punctuation))
        if engine.fileRange(in: token, mode: .alternative) == 0..<token.count {
            return token + engine.reading(String(raw.suffix(punctuation)))
        }
        let ext = parts[dot + 1]
        let suffix = parts.dropFirst(dot + 2)
        let splitHeader = ext.raw == "hwo" && ext.text == engine.reading(ext.raw)
        let particle = splitHeader ? engine.reading("wo") : ""
        guard Engine.isParticle(splitHeader ? particle : suffix.first?.text ?? "") else { return nil }
        let filename = parts.prefix(dot + 1).map(\.raw).joined() + (splitHeader ? "h" : ext.raw)
        guard engine.fileRange(in: filename, mode: .alternative) == 0..<filename.count else { return nil }
        return filename + particle + suffix.map(\.text).joined()
    }

    private func calendarChoices(for reading: String) -> [String] {
        let exact = Self.calendarChoices(reading)
        guard exact.isEmpty, raw.count <= Engine.conversionLimit, reading.contains("じ"), let first = paths.first,
              !raw.reversed().drop(while: { ".,。、！？!?".contains($0) }).contains(".") else { return exact }
        func clocks(_ kana: String) -> [String] {
            guard Self.hasSpokenClockPrefix(kana) else { return [] }
            for marker in kana.matches(of: /じ|はん|[ふぷ]ん/).reversed() {
                let end = marker.range.upperBound
                var times = Self.clockChoices(String(kana[..<end]))
                guard !times.isEmpty else { continue }
                var tail = kana[end...]
                if let qualifier = Engine.clockQualifier(tail) {
                    guard !raw.contains(where: \.isUppercase) else { return [] }
                    times = times.map { $0 + qualifier.text }
                    tail = qualifier.tail
                }
                if tail.isEmpty { return times }
                let particle = [tail.prefix(2), tail.prefix(1)].first { Engine.isParticle(String($0)) }
                let followsParticle = particle.map { tail.dropFirst($0.count).first != "ー" } ?? false
                let parts = first.segments
                guard tail.allSatisfy({ !$0.isASCII || "!?".contains($0) }) else { return [] }
                func suffixText(in parts: [Segment]) -> String? {
                    for i in parts.indices.dropFirst() where tail.hasPrefix(parts[i].text) {
                        let suffix = parts[i...]
                        if engine.reading(suffix.map(\.raw).joined()) == tail {
                            return suffix.map(\.text).joined()
                        }
                    }
                    return nil
                }
                if followsParticle || tail.wholeMatch(of: /[。、！？!?]+/) != nil {
                    if let duration = tail.prefixMatch(of: /(.+?)っ?[ふぷ]んかん/),
                       Engine.dateNumbers[String(duration.1)] != nil { return [] }
                    if first.text == reading { return times.map { $0 + tail } }
                    if let text = suffixText(in: parts) { return times.map { $0 + text } }
                }
                // A minute reading can split the next word, as in 3時に噴水.
                if kana[..<end].hasSuffix("じにふん"), parts.indices.dropFirst().contains(where: { i in
                    let word = parts[i]
                    guard parts[i - 1].text == "に", !word.text.hasPrefix("分"),
                          word.text.unicodeScalars.contains(where: \.properties.isIdeographic) else { return false }
                    let wordReading = engine.reading(word.raw)
                    let particleLength = followsParticle ? (particle?.count ?? 0) : 0
                    let next = parts.dropFirst(i + 1).first
                    return wordReading.hasPrefix("ふん") && wordReading.count > 2 + particleLength
                        && (next.map { $0.text == engine.reading($0.raw) } ?? true)
                        && engine.reading(parts[i...].map(\.raw).joined()) == kana[marker.range.lowerBound...]
                }), !followsParticle || !paths.prefix(Self.pageSize).dropFirst().contains(where: {
                    suffixText(in: $0.segments) != nil
                }) { continue }
                return []
            }
            return []
        }
        let choices = clocks(reading)
        if choices.isEmpty, reading.hasPrefix("ごぜ"), let prefix = raw.prefixMatch(of: /(?i)gozenn?(?=[aiueoy])/) {
            return clocks(engine.reading("gozen'" + raw[prefix.range.upperBound...]))
        }
        return choices
    }

    private mutating func choose() {
        let reading = engine.reading(raw)
        let calendar = calendarChoices(for: reading)
        let symbols = Self.symbolChoices[reading] ?? []
        var values = (calendar + Self.numberChoices(raw) + symbols)
            .filter { $0 != paths.first?.text }
        if let phrase = Self.phraseChoice(raw), !paths.contains(where: { $0.text == phrase }) {
            values.append(phrase)
        }
        if let file = ambiguousFileChoice(),
           !values.contains(file), !paths.prefix(Self.pageSize).contains(where: { $0.text == file }) {
            values.append(file)
        }
        let spellings = engine.readingCorrections(reading, for: raw)
        for text in spellings where !values.contains(text) && !paths.prefix(Self.pageSize).contains(where: { $0.text == text }) {
            values.append(text)
        }
        phase = .choosing(generatedCount: values.count)
        guard !values.isEmpty else { return }
        paths.removeAll { values.contains($0.text) }
        let visible = paths.prefix(Self.pageSize).indices.dropFirst().filter { spellings.contains(paths[$0].text) }
        let start = max(1, Self.pageSize - values.count - visible.count)
        for (offset, index) in visible.enumerated() where index > start + offset {
            paths.insert(paths.remove(at: index), at: start + offset)
        }
        let additions = values.map { Candidate(segments: [Segment(raw: raw, text: $0)], cost: 0) }
        paths.insert(contentsOf: additions, at: 1)
    }

    private mutating func commit() -> String {
        let result = finalizedText
        beforeCorrection = nil
        if sessionLearning, case .choosing(let generatedCount) = phase, selected > generatedCount,
           raw.utf8.count <= 256, result.utf8.count <= 256 {
            remember(Segment(raw: raw, text: result))
        }
        reset()
        return result
    }

    private func converted(_ input: String, function: Int) -> Segment {
        var text = function >= 9 ? input : engine.reading(input)
        if function == 7 || function == 8 {
            text = text.applyingTransform(.hiraganaToKatakana, reverse: false) ?? text
        }
        if function == 8 || function == 9 {
            text = text.applyingTransform(.fullwidthToHalfwidth, reverse: function == 9) ?? text
        }
        return Segment(raw: input, text: text)
    }

    private mutating func edit(_ i: Int, in parts: [Segment]) {
        saveTypingPreview()
        beforeSuggestion = nil
        let current = parts[i]
        let alternatives = ranked(current.raw).map(\.text).filter { $0 != current.text }
        paths = ([current.text] + alternatives).map { text in
            var copy = parts
            copy[i] = Segment(raw: current.raw, text: text)
            return Candidate(segments: copy, cost: 0)
        }
        phase = .editing(i)
        selected = 0
    }

    private mutating func resize(_ i: Int, expand: Bool) {
        let parts = segments
        let tail = parts[i...].map(\.raw).joined()
        let size = parts[i].raw.count
        let offsets = expand ? stride(from: size + 1, through: tail.count, by: 1)
                             : stride(from: size - 1, through: 1, by: -1)
        let reading = engine.reading(tail)
        for offset in offsets {
            let head = String(tail.prefix(offset))
            let rest = String(tail.dropFirst(offset))
            guard engine.reading(head) + engine.reading(rest) == reading else { continue }
            let first = Segment(raw: head, text: ranked(head)[0].text)
            let suffix = rest.isEmpty ? [] : ranked(rest)[0].segments
            edit(i, in: Array(parts.prefix(i)) + [first] + suffix)
            return
        }
    }
}
