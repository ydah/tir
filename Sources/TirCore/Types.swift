public struct Segment: Codable, Hashable, Sendable {
    public let raw: String
    public let text: String

    public init(raw: String, text: String) {
        self.raw = raw
        self.text = text
    }
}

public struct Candidate: Codable, Hashable, Sendable {
    public let segments: [Segment]
    public let cost: Int
    public var text: String { segments.map(\.text).joined() }

    public init(segments: [Segment], cost: Int) {
        self.segments = segments
        self.cost = cost
    }
}

public protocol Converter: Sendable {
    func candidates(_ input: String, context: String, limit: Int) -> [Candidate]
}
