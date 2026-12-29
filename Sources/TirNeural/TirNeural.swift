import NaturalLanguage
import TirCore

public actor Reranker {
    public static let shared = Reranker()
    private lazy var embedding = NLEmbedding.sentenceEmbedding(for: .japanese)

    public func rank(_ candidates: [Candidate], context: String) -> [Candidate] {
        guard candidates.count > 1, !context.isEmpty, !Task.isCancelled,
              let embedding else { return candidates }
        var scored = [Candidate]()
        for candidate in candidates {
            if Task.isCancelled { return candidates }
            let distance = embedding.distance(between: context, and: candidate.text)
            let bonus = distance.isFinite ? Int(1000 * max(0, min(1, 1 - distance))) : 0
            scored.append(Candidate(segments: candidate.segments, cost: candidate.cost - bonus))
        }
        return scored.sorted { $0.cost < $1.cost }
    }
}
