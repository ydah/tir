import Foundation
import Testing
import TirCore

@Test func candidateSearchKeepsDistinctCompletions() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")

    let prefixes = (0..<16).map { "め\t0\t\($0 % 2 * 2)\t\($0)\t代\($0)\n" }.joined()
    let duplicates = String(repeating: "せ\t0\t0\t-600\t背\n", count: 60)
    let words = prefixes + duplicates + "め\t0\t1\t100\t目\nそ\t2\t0\t0\t印\nせ\t0\t0\t-500\t瀬\n"
    try words.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "3\n0\n0\n3000\n0\n0\n0\n0\n0\n3000\n".write(
        to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)

    let single = engine.candidates("meso", limit: 1)
    let nine = engine.candidates("meso", limit: 9)
    #expect(single.first?.text == "目印")
    #expect(single.map(\.text) == nine.prefix(1).map(\.text))
    #expect(nine.count == 9)
    #expect(engine.candidates("se", limit: 2).map(\.text) == ["背", "瀬"])

    #expect(engine.candidates("Meそ", limit: 1) == [
        Candidate(segments: [Segment(raw: "Me", text: "目"), Segment(raw: "そ", text: "印")], cost: 100),
    ])
    #expect(Array(engine.lattice("Meそ")[0].prefix(4)) == [
        Candidate(segments: [Segment(raw: "Me", text: "め")], cost: 7500),
        Candidate(segments: [Segment(raw: "Me", text: "メ")], cost: 7800),
        Candidate(segments: [Segment(raw: "Me", text: "代0")], cost: 0),
        Candidate(segments: [Segment(raw: "Me", text: "代10")], cost: 10),
    ])
}
