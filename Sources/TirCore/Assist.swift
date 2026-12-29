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
}
