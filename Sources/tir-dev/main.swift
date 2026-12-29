import Darwin
import Foundation
import TirCore
import TirNeural

private let usage = """
tir-dev probe ASCII
tir-dev convert KEYS [CONTEXT]
tir-dev type [--live] KEYS [CONTEXT]
tir-dev bench [DIRECTORY]
tir-dev typing [--live] EXAMPLES.jsonl ...
tir-dev latency [--live] [KEYS [CONTEXT]]
tir-dev dict build [SOURCE [OUTPUT]]
tir-dev dump-lattice KEYS [CONTEXT]
tir-dev replay EXAMPLES.jsonl [--learn]
tir-dev learn rebuild EXAMPLES.jsonl OUTPUT.json

Set TIR_DICTIONARY and TIR_USER_DICTIONARY to override the dictionary files.
"""
private let environment = ProcessInfo.processInfo.environment
private func file(_ name: String) -> URL { URL(filePath: name) }

private func examples(_ path: String) throws -> [Example] {
    let data = try Data(contentsOf: file(path))
    let rows = try data.split(separator: 10).map { try JSONDecoder().decode(Example.self, from: $0) }
    guard !rows.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
    return rows
}

private struct Dump: Encodable {
    let raw: String
    let reading: String
    let lattice: [[Candidate]]
    let candidates: [Candidate]
}

private func latency(_ engine: Engine, keys: String, context: String, live: Bool) throws {
    guard !keys.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
    var samples = [Double]()
    var cpuNanoseconds: UInt64 = 0
    for _ in 0..<20 {
        var composition = Composition(engine: engine, live: live)
        composition.context = context
        let cpuStart = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        for key in keys {
            let start = ContinuousClock.now
            let commit = composition.replayKey(key)
            let text = composition.marked
            let elapsed = (ContinuousClock.now - start).components
            guard commit != nil, !text.isEmpty else { throw CocoaError(.executableRuntimeMismatch) }
            samples.append(Double(elapsed.seconds) * 1000 + Double(elapsed.attoseconds) / 1e15)
        }
        cpuNanoseconds += clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - cpuStart
    }
    samples.sort()
    func percentile(_ p: Int) -> Double { samples[(samples.count * p - 1) / 100] }
    let cpuPerKey = Double(cpuNanoseconds) / Double(samples.count) / 1000
    print(String(format: "composition n=%d p50 %.3f ms p95 %.3f ms p99 %.3f ms cpu/key %.3f us",
                 samples.count, percentile(50), percentile(95), percentile(99), cpuPerKey))
}

private func run() throws {
    var args = Array(CommandLine.arguments.dropFirst())
    let command = args.first
    let live = ["type", "typing", "latency"].contains(command ?? "") && args.dropFirst().first == "--live"
    if live { args.remove(at: 1) }
    if command == "dict", args.count >= 2, args[1] == "build", args.count <= 4 {
        let directory = file(args.count >= 3 ? args[2] : "Data/mozc")
        let output = file(args.count == 4 ? args[3] : "Data/dictionary.bin")
        try Engine.buildDictionary(from: directory, to: output)
        print(output.path)
        return
    }
    let standard = "Data/dictionary.bin"
    let dictionary = environment["TIR_DICTIONARY"] ?? (FileManager.default.fileExists(atPath: standard) ? standard : nil)
    let engine = try Engine(dictionary: dictionary.map(file), userDictionary: environment["TIR_USER_DICTIONARY"].map(file))
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    let context = args.count == 3 ? args[2] : ""
    switch command {
    case "probe" where args.count == 2:
        guard let text = Probe.output(for: args[1]) else { throw CocoaError(.fileReadCorruptFile) }
        print(text)
    case "convert" where (2...3).contains(args.count):
        var state = Composition(engine: engine)
        state.context = context
        state.restore(args[1])
        for choice in state.choices { print(choice) }
    case "type" where (2...3).contains(args.count):
        var state = Composition(engine: engine, live: live)
        state.context = context
        var prefix = ""
        for key in args[1] { prefix += state.replayKey(key) ?? "" }
        print(prefix + state.marked)
        prefix += state.handle(.space) ?? ""
        print(prefix + (state.handle(.enter) ?? ""))
    case "typing" where args.count >= 2:
        let score = try Benchmark.typing(files: args.dropFirst().map(file), engine: engine, live: live)
        print(String(decoding: try encoder.encode(score), as: UTF8.self))
    case "bench" where args.count <= 2:
        print(try Benchmark.run(directory: file(args.count == 2 ? args[1] : "Bench"), engine: engine))
    case "latency" where args.count <= 3:
        try latency(engine, keys: args.count >= 2 ? args[1] : "kyouhagithubnipushshita", context: context, live: live)
    case "dump-lattice" where (2...3).contains(args.count):
        let input = args[1]
        let dump = Dump(raw: input, reading: engine.reading(input), lattice: engine.lattice(input, context: context),
                        candidates: engine.candidates(input, context: context))
        print(String(decoding: try encoder.encode(dump), as: UTF8.self))
    case "replay" where args.count == 2 || (args.count == 3 && args[2] == "--learn"):
        let replay = Replay.measure(try examples(args[1]), engine: engine, learn: args.count == 3)
        print("characters=\(replay.characters) misses=\(replay.misses) estimatedCorrections=\(replay.corrections) per1000=\(replay.perThousand)")
    case "learn" where args.count == 4 && args[1] == "rebuild":
        let result = Replay.rebuild(try examples(args[2]))
        try encoder.encode(result).write(to: file(args[3]), options: .withoutOverwriting)
    case "--help", "-h": print(usage)
    default:
        FileHandle.standardError.write(Data((usage + "\n").utf8))
        exit(64)
    }
}

do { try run() }
catch {
    FileHandle.standardError.write(Data("tir-dev: \(error.localizedDescription)\n".utf8))
    exit(1)
}
