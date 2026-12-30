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

    package mutating func appendSuggestion(_ text: String) -> Bool {
        guard !text.isEmpty, !suggestions.contains(text) else { return false }
        suggestions.append(text)
        return true
    }
}
