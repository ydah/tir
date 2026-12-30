import Foundation

public struct Example: Decodable, Sendable {
    let raw: String
    let text: String
    let first: String?
    let context: String?
    let undone: Bool?
    let segments: [Segment]?
}

public struct Replay {
    public typealias Preferences = [String: [String: Int]]
    public private(set) var preferences: Preferences = [:]
    public private(set) var corrections = 0
    public private(set) var characters = 0
    public private(set) var misses = 0
    public var perThousand: Double { 1000 * Double(corrections) / Double(max(1, characters)) }

    static func ranked(
        _ choices: [Candidate], raw: String, preferences: Preferences, afterPrefix: Bool = false
    ) -> [Candidate] {
        guard !preferences.isEmpty else { return choices }
        // Within a phrase, a previous whole-input choice carries the weight of segment evidence.
        let segmentWeight = 0.25
        func bonus(_ candidate: Candidate) -> Double {
            var value = Double(preferences[raw]?[candidate.text] ?? 0) * (afterPrefix ? segmentWeight : 1)
            for (index, part) in candidate.segments.enumerated() where part.raw != raw {
                let weight = afterPrefix || index > 0 ? segmentWeight : 1
                value += Double(preferences[part.raw]?[part.text] ?? 0) * weight
            }
            return value
        }
        let scored = choices.map { ($0, bonus($0)) }
        guard scored.contains(where: { $0.1 != 0 }) else { return choices }
        return scored.sorted { Double($0.0.cost) - $0.1 < Double($1.0.cost) - $1.1 }.map(\.0)
    }

    static func includingWholePreferences(
        _ choices: [Candidate], raw: String, preferences: Preferences, search: () -> [Candidate]
    ) -> [Candidate] {
        guard choices.count == Composition.pageSize, let preferred = preferences[raw] else { return choices }
        var missing = Set(preferred.lazy.filter { $0.value > 0 }.map(\.key))
        guard !missing.isEmpty else { return choices }
        missing.subtract(choices.lazy.map(\.text))
        guard !missing.isEmpty else { return choices }

        var result = choices
        for candidate in search() {
            guard missing.remove(candidate.text) != nil else { continue }
            result.append(candidate)
            if missing.isEmpty { break }
        }
        return result
    }

    private mutating func learn(_ example: Example) {
        preferences[example.raw, default: [:]][example.text, default: 0] += 800
        if let first = example.first, first != example.text {
            preferences[example.raw, default: [:]][first, default: 0] -= 400
        }
        for segment in example.segments ?? [] where segment.raw != example.raw {
            preferences[segment.raw, default: [:]][segment.text, default: 0] += 200
        }
    }

    public static func rebuild(_ examples: [Example]) -> Preferences {
        var result = Replay()
        for example in examples where example.undone != true { result.learn(example) }
        return result.preferences
    }

    public static func measure(_ examples: [Example], engine: any Converter, learn: Bool) -> Replay {
        var result = Replay()
        for example in examples where example.undone != true {
            let context = example.context ?? ""
            let firstPage = engine.candidates(example.raw, context: context, limit: Composition.pageSize)
            let choices = includingWholePreferences(firstPage, raw: example.raw, preferences: result.preferences) {
                engine.candidates(example.raw, context: context, limit: Composition.searchLimit)
            }
            let ordered = ranked(choices, raw: example.raw, preferences: result.preferences).prefix(Composition.pageSize)
            if let rank = ordered.firstIndex(where: { $0.text == example.text }) {
                if rank > 0 { result.corrections += 1 }
            } else {
                result.misses += 1
                // shortcut: estimate a full retype for misses, replace when edit events are available.
                result.corrections += (ordered.first?.text.count ?? 0) + example.raw.count
            }
            result.characters += example.text.count
            if learn { result.learn(example) }
        }
        return result
    }
}
