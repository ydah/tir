import Foundation

public enum Request: Codable, Sendable {
    case search(raw: String, context: String, bias: Int)
    case translate(String)
    case proofread(String)
}

public struct Response: Codable, Sendable {
    public var candidates: [Candidate]
    public var suggestions: [String]
    public var translations: [String: String]

    public init(candidates: [Candidate] = [], suggestions: [String] = [], translations: [String: String] = [:]) {
        self.candidates = candidates
        self.suggestions = suggestions
        self.translations = translations
    }

    private static let greetings: [Substring: String] = [
        "おはようございます": "Good morning",
        "こんにちは": "Hello",
        "こんばんは": "Good evening",
        "おやすみなさい": "Good night",
        "ありがとうございます": "Thank you very much",
        "ありがとうございました": "Thank you very much",
        "はじめまして": "Nice to meet you",
        "初めまして": "Nice to meet you",
        "さようなら": "Goodbye",
        "おめでとうございます": "Congratulations",
        "申し訳ありません": "I'm sorry",
        "もうしわけありません": "I'm sorry",
    ]

    package init(greeting text: String) {
        self.init()
        let suffix = switch text.last {
        case "。": "."
        case "！", "!": "!"
        default: ""
        }
        if let english = Self.greetings[text.dropLast(suffix.count)] {
            suggestions = [english + suffix]
        }
    }

    private static let spellings = [
        "teh": "the", "thier": "their", "becuase": "because", "adress": "address",
        "recieve": "receive", "recieved": "received", "recieving": "receiving",
        "coudl": "could", "shoudl": "should", "woudl": "would", "tommorow": "tomorrow",
        "seperate": "separate", "definately": "definitely", "enviroment": "environment",
        "neccessary": "necessary",
    ]

    private static func correctSpelling(_ text: String) -> String {
        let words = text.split(whereSeparator: \.isWhitespace)
        guard words.count > 1,
              words.allSatisfy({ $0.wholeMatch(of: /[A-Za-z]+(?:['’][A-Za-z]+)?[,.!?]?/) != nil }) else { return text }
        return text.replacing(/[A-Za-z'’]+/) { match in
            let word = String(match.output)
            if let fixed = spellings[word] { return fixed }
            guard match.range.lowerBound == words[0].startIndex, let fixed = spellings[word.lowercased()],
                  word == word.capitalized else { return word }
            return fixed.capitalized
        }
    }

    package init?(proofread text: String, correction: String?) {
        let whitespace = CharacterSet.whitespacesAndNewlines
        let correction = (correction ?? Self.correctSpelling(text)).trimmingCharacters(in: whitespace)
        let original = text.unicodeScalars
        guard !correction.isEmpty,
              let first = original.firstIndex(where: { !whitespace.contains($0) }),
              let last = original.lastIndex(where: { !whitespace.contains($0) }) else { return nil }
        let fixed = String(original[..<first]) + correction + String(original[original.index(after: last)...])
        guard fixed != text else { return nil }
        self.init(suggestions: [fixed, text], translations: [fixed: "校正案", text: "原文"])
    }

    package mutating func appendSuggestion(_ text: String) -> Bool {
        guard !text.isEmpty, !suggestions.contains(text) else { return false }
        suggestions.append(text)
        return true
    }
}
