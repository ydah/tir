import Foundation

public enum Benchmark {
    private struct Item: Decodable {
        let input: String
        let context_text: String
        let expected_output: [String]
    }

    public static func typing(files: [URL], engine: Engine, live: Bool = false) throws -> TypingScore {
        var score = TypingScore()
        for file in files {
            let rows = try Data(contentsOf: file).split(separator: 10)
            guard !rows.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
            for row in rows {
                let item = try JSONDecoder().decode(Item.self, from: row)
                guard !item.input.isEmpty, item.input.utf8.allSatisfy({ (33...126).contains($0) }),
                      !item.expected_output.isEmpty, !item.expected_output.contains("") else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                score.add(keys: item.input, context: item.context_text, answers: item.expected_output,
                          engine: engine, live: live)
            }
        }
        return score
    }

    private struct Sentence: Decodable {
        let reading: String
        let context: String
        let answers: [String]
    }

    public static func run(directory: URL, engine: any Converter) throws -> String {
        try run(directory: directory) { input, context in
            engine.candidates(input, context: context, limit: 9).first?.text
        }
    }

    public static func run(directory: URL, convert: (String, String) -> String?) throws -> String {
        let decoder = JSONDecoder()
        var results = [String]()
        let regression = directory.appending(path: "regression.jsonl")
        let ajimee = directory.appending(path: "data/ajimee.json")
        let mck = directory.appending(path: "data/mck.json")
        for file in [regression, ajimee, mck] where FileManager.default.fileExists(atPath: file.path) {
            let data = try Data(contentsOf: file)
            if file == mck {
                let groups = try decoder.decode([[Sentence]].self, from: data)
                results.append(try score("MCK-Bench", groups, normalize: true, convert: convert))
            } else {
                let rows = file == ajimee
                    ? try decoder.decode([Item].self, from: data)
                    : try data.split(separator: 10).map { try decoder.decode(Item.self, from: $0) }
                let groups = rows.map { [Sentence(reading: $0.input, context: $0.context_text, answers: $0.expected_output)] }
                results.append(try score(file == ajimee ? "AJIMEE-Bench" : "regression", groups, normalize: false, convert: convert))
            }
        }
        guard !results.isEmpty else { throw CocoaError(.fileReadNoSuchFile, userInfo: [NSURLErrorKey: directory]) }
        return results.joined(separator: "\n")
    }

    private static func score(
        _ name: String, _ groups: [[Sentence]], normalize: Bool, convert: (String, String) -> String?
    ) throws -> String {
        guard !groups.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        var times = [Double]()
        var correct = 0
        var passed = 0
        var missing = 0
        for group in groups {
            guard !group.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
            var allCorrect = true
            for row in group {
                guard !row.reading.isEmpty, !row.answers.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
                let start = ContinuousClock.now
                let output = convert(row.reading, row.context)
                let elapsed = (ContinuousClock.now - start).components
                times.append(Double(elapsed.seconds) * 1000 + Double(elapsed.attoseconds) / 1e15)
                if output == nil { missing += 1 }
                guard let output, row.answers.contains(where: { answer in
                    if normalize {
                        return answer.precomposedStringWithCompatibilityMapping == output.precomposedStringWithCompatibilityMapping
                    }
                    return answer.utf8.elementsEqual(output.utf8)
                }) else {
                    allCorrect = false
                    continue
                }
                correct += 1
            }
            if allCorrect { passed += 1 }
        }
        times.sort()
        func rate(_ count: Int, _ total: Int) -> String {
            "\(count)/\(total) " + String(format: "(%.2f%%)", 100 * Double(count) / Double(total))
        }
        var summary = "\(name) \(rate(correct, times.count))"
        if normalize { summary += " groups \(rate(passed, groups.count))" }
        summary += " missing \(missing)"
        let middle = times.count / 2
        let median = (times[middle] + times[(times.count - 1) / 2]) / 2
        return summary + String(format: " p50 %.3f ms p95 %.3f ms p99 %.3f ms",
                                median, times[(times.count * 95 - 1) / 100], times[(times.count * 99 - 1) / 100])
    }
}
