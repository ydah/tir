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
    let words = prefixes + duplicates + "め\t0\t1\t100\t目\nそ\t2\t0\t0\t印\nせ\t0\t0\t-500\t瀬\nめそせ\t0\t0\t-500\t一語\n"
    try words.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "3\n0\n0\n3000\n0\n0\n0\n0\n0\n3000\n".write(
        to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)

    let single = engine.candidates("meso", limit: 1)
    let nine = engine.candidates("meso", limit: 9)
    #expect(single.first?.text == "目印")
    #expect(single == Array(nine.prefix(1)))
    #expect(nine.count == 9)
    #expect(engine.candidates("se", limit: 2).map(\.text) == ["背", "瀬"])

    let tied = engine.candidates("mesose", limit: 1)
    let alternatives = engine.candidates("mesose", limit: 9)
    #expect(tied == [Candidate(segments: [Segment(raw: "mesose", text: "一語")], cost: -500)])
    #expect(tied == Array(alternatives.prefix(1)))
    #expect(alternatives.prefix(2).map(\.cost) == [-500, -500])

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

@Test func candidateSearchPreservesCostsAndCanonicalDeduplication() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "dict.bin")

    let words = "め\t0\t7\t0\tカ\u{3099}\nめ\t0\t8\t0\tガ\nめ\t0\t1\t30\t芽\nそ\t7\t1\t20\t印\nそ\t0\t1\t0\t素\n"
        + "が\t0\t1\t0\t素\n"
    try words.write(to: root.appending(path: "dictionary00.txt"), atomically: true, encoding: .utf8)
    try "2\n0\n100\n50\n0\n".write(
        to: root.appending(path: "connection_single_column.txt"), atomically: true, encoding: .utf8)
    try Engine.buildDictionary(from: root, to: file)
    let engine = try Engine(dictionary: file, userDictionary: nil)

    let candidates = engine.candidates("meso", limit: 4)
    #expect(candidates.map(\.text) == ["ガ素", "ガ印", "芽印", "芽素"])
    #expect(candidates.map(\.cost) == [50, 70, 100, 130])
    #expect(candidates.first?.segments.map(\.raw) == ["me", "so"])
    #expect(candidates.first?.text.utf8.elementsEqual("カ\u{3099}素".utf8) == true)

    let single = engine.candidates("meso", limit: 1)
    #expect(single == Array(engine.candidates("meso", limit: 9).prefix(1)))
    #expect(single.first?.text.utf8.elementsEqual("カ\u{3099}素".utf8) == true)

    let first = try #require(engine.candidates("Meか\u{3099}", limit: 1).first)
    #expect(first.segments.map(\.raw).map { Array($0.utf8) } == ["Me", "か\u{3099}"].map { Array($0.utf8) })
}
