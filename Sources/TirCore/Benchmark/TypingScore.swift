import Foundation

extension Composition {
    package mutating func replayKey(_ key: Character) -> String? {
        let committed = handle(.text(String(key)))
        // InputController uses the latest automatic commit as context for the remaining keys.
        if let committed, !committed.isEmpty { context = String(committed.suffix(48)) }
        return committed
    }
}

public struct TypingScore: Encodable {
    public private(set) var count = 0
    public private(set) var correct = 0
    public private(set) var characters = 0
    public private(set) var corrections = 0
    public private(set) var misses = 0
    public private(set) var unhandled = 0

    public init() {}

    package mutating func add(keys: String, context: String, answers: [String], engine: Engine, live: Bool) {
        var session = Composition(engine: engine, live: live)
        session.context = context
        var prefix = ""
        for key in keys {
            guard let text = session.replayKey(key) else { unhandled += 1; continue }
            prefix += text
        }
        if let text = session.handle(.space) { prefix += text } else { unhandled += 1 }
        var first = session
        let output = prefix + (first.handle(.enter) ?? "")
        count += 1
        characters += answers[0].count
        if answers.contains(output) {
            correct += 1
            return
        }
        if answers.contains(String(output.dropLast())) {
            corrections += 1
            return
        }
        for number in (1...Composition.pageSize).prefix(session.lazyChoices.count) {
            var choice = session
            if let committed = choice.handle(.text(String(number))), choice.raw.isEmpty,
               answers.contains(prefix + committed) {
                corrections += 1
                return
            }
        }
        misses += 1
        corrections += output.count + keys.count
    }
}
