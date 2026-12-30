import Foundation

struct Word: Sendable {
    let text: String
    let cost: Int
    var left = 0
    var right = 0
}

// TIR1, row count, matrix width, romaji byte count, romaji TSV, Int32 matrix,
// UInt32 row offsets, then UTF-8 rows sorted by reading. All integers are little endian.
struct Mozc: Sendable {
    struct Reading: Hashable, Sendable {
        let text: String

        static func == (lhs: Reading, rhs: Reading) -> Bool {
            lhs.text.utf8.elementsEqual(rhs.text.utf8)
        }

        func hash(into hasher: inout Hasher) {
            var text = text
            text.withUTF8 { hasher.combine(bytes: UnsafeRawBufferPointer($0)) }
        }
    }

    fileprivate static let correctionPrefix = "\t"
    let romaji: Romaji
    private let data: Data
    private let count: Int
    private let width: Int
    private let matrix: Int
    private let offsets: Int
    var hasConnections: Bool { width > 0 }

    init(_ url: URL) throws {
        let bytes = try Data(contentsOf: url, options: .alwaysMapped)
        guard bytes.count >= 16, bytes.starts(with: "TIR1".utf8) else { throw CocoaError(.fileReadCorruptFile) }
        let n = bytes.integer(4), w = bytes.integer(8), size = bytes.integer(12)
        guard n > 0, w <= 65535, size + 16 + 4 * (w * w + n + 1) <= bytes.count else {
            throw CocoaError(.fileReadCorruptFile)
        }
        count = n
        width = w
        matrix = 16 + size
        offsets = matrix + w * w * 4
        romaji = size == 0 ? .standard : Romaji(tsv: String(decoding: bytes[16..<matrix], as: UTF8.self))
        data = bytes
    }

    func withConnectionMatrix<Result>(_ body: (UnsafeRawBufferPointer, Int) -> Result) -> Result {
        data.withUnsafeBytes {
            body(UnsafeRawBufferPointer(rebasing: $0[matrix..<offsets]), width)
        }
    }

    func words(_ reading: String) -> (words: [Word], hasLonger: Bool) {
        var reading = reading
        return reading.withUTF8 { $0.first == Self.correctionPrefix.utf8.first ? ([], false) : words($0) }
    }

    func readingCorrections(_ reading: String) -> [String] {
        var key = Self.correctionPrefix + reading
        return key.withUTF8 { words($0).words.map(\.text) }
    }

    private func words(_ key: UnsafeBufferPointer<UInt8>) -> (words: [Word], hasLonger: Bool) {
        return data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            func offset(_ i: Int) -> Int {
                Int(UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: offsets + i * 4, as: UInt32.self)))
            }
            func row(_ i: Int) -> Slice<UnsafeRawBufferPointer> {
                let start = offset(i), end = offset(i + 1)
                guard start < end, end <= bytes.count else { return bytes[0..<0] }
                return bytes[start..<end]
            }
            func comparePrefix(_ slice: Slice<UnsafeRawBufferPointer>) -> Int32 {
                let length = min(slice.count, key.count)
                guard length > 0 else { return 0 }
                return memcmp(bytes.baseAddress! + slice.startIndex, key.baseAddress!, length)
            }
            var low = 0, high = count
            while low < high {
                let mid = (low + high) / 2
                let slice = row(mid)
                let order = comparePrefix(slice)
                if order < 0 || (order == 0 && slice.count < key.count) {
                    low = mid + 1
                } else {
                    high = mid
                }
            }
            var result = [Word]()
            for i in low..<count {
                let slice = row(i)
                guard slice.count > key.count, comparePrefix(slice) == 0 else { break }
                if slice[slice.startIndex + key.count] != 9 { return (result, true) }
                var cursor = slice.startIndex + key.count + 1
                func number() -> Int? {
                    let negative = cursor < slice.endIndex && bytes[cursor] == 45
                    if negative { cursor += 1 }
                    let start = cursor
                    var value = 0
                    while cursor < slice.endIndex, (48...57).contains(bytes[cursor]) {
                        value = value * 10 + Int(bytes[cursor]) - 48
                        guard value <= 2_147_483_648 else { return nil }
                        cursor += 1
                    }
                    guard cursor > start, cursor < slice.endIndex, bytes[cursor] == 9 else { return nil }
                    cursor += 1
                    return negative ? -value : value
                }
                guard let left = number(), let right = number(), let cost = number() else { continue }
                let text = bytes[cursor..<slice.endIndex].prefix(while: { $0 != 9 })
                guard !text.isEmpty else { continue }
                // shortcut: unconnected inflections can cost zero, use a word penalty until a matrix is installed.
                result.append(Word(text: String(decoding: text, as: UTF8.self), cost: cost + (hasConnections ? 0 : 4500),
                                   left: left, right: right))
            }
            return (result, false)
        }
    }
}

extension Engine {
    public static func buildDictionary(from directory: URL, to output: URL) throws {
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        let corrupt = CocoaError(.fileReadCorruptFile)
        let tsv = directory.appending(path: "romanji-hiragana.tsv")
        let romaji = FileManager.default.fileExists(atPath: tsv.path) ? try Data(contentsOf: tsv) : Data()
        var width = 0
        var costs = Data()
        let matrix = directory.appending(path: "connection_single_column.txt")
        if FileManager.default.fileExists(atPath: matrix.path) {
            let lines = try Data(contentsOf: matrix).split(separator: 10)
            guard let header = lines.first, let size = UInt16(String(decoding: header, as: UTF8.self)),
                  lines.count == Int(size) * Int(size) + 1 else { throw corrupt }
            width = Int(size)
            for line in lines.dropFirst() {
                guard let cost = Int32(String(decoding: line, as: UTF8.self)) else { throw corrupt }
                costs.put(UInt32(bitPattern: cost))
            }
        }
        var rows = [Substring]()
        var pairCosts = [Mozc.Reading: Int]()
        var compounds = [Substring]()
        var writtenReadings = Set<Substring>()
        let userBoundary = costs.withUnsafeBytes { 2 * ConnectionCosts(matrix: $0, width: width).connection(0, 0) }
        for url in files.sorted(by: { $0.path < $1.path }) where url.lastPathComponent.hasPrefix("dictionary") && url.pathExtension == "txt" {
            let text = try String(contentsOf: url, encoding: .utf8)
            for row in text.split(whereSeparator: \.isNewline) where !row.hasPrefix("#") {
                let f = row.split(separator: "\t", omittingEmptySubsequences: false)
                guard f.count >= 5, !f[0].isEmpty, let left = UInt16(f[1]), let right = UInt16(f[2]),
                      let cost = Int32(f[3]), !f[4].isEmpty else { throw corrupt }
                rows.append(row)
                if f[0].unicodeScalars.first?.properties.isIdeographic == true { writtenReadings.insert(f[0]) }
                guard width > 0, (6...16).contains(f[4].utf8.count), f[0].utf8.count <= 48,
                      f[4].unicodeScalars.allSatisfy(\.properties.isIdeographic),
                      f[0].unicodeScalars.allSatisfy({ (0x3041...0x3096).contains($0.value) }) else { continue }
                let count = f[4].unicodeScalars.count
                guard count == 2 || count == 4 else { continue }
                let word = Word(text: String(f[4]), cost: Int(cost), left: Int(left), right: Int(right))
                let total = costs.withUnsafeBytes { ConnectionCosts(matrix: $0, width: width).standalone(word) }
                if count == 2 {
                    let key = Mozc.Reading(text: word.text + f[0])
                    pairCosts[key] = min(total, pairCosts[key, default: .max])
                } else if total - word.cost >= userBoundary {
                    compounds.append(row)
                }
            }
        }
        guard !rows.isEmpty else { throw corrupt }
        if let url = files.first(where: { $0.lastPathComponent == "reading_correction.tsv" }) {
            let text = try String(contentsOf: url, encoding: .utf8)
            let count = rows.count
            let pattern = /([^\s\p{Cc}]+)\t([ぁ-ゖー]+)\t[ぁ-ゖー]+/
            for row in text.split(whereSeparator: \.isNewline) where !row.hasPrefix("#") {
                guard let (_, word, misreading) = row.wholeMatch(of: pattern)?.output else { throw corrupt }
                rows.append("\(Mozc.correctionPrefix)\(misreading)\t0\t0\t0\t\(word)"[...])
            }
            guard rows.count > count else { throw corrupt }
        }
        for row in compounds {
            let f = row.split(separator: "\t", omittingEmptySubsequences: false)
            let head = f[4].prefix(2), tail = f[4].suffix(2)
            for index in f[0].indices.dropFirst(2).dropLast() {
                let prefix = f[0][..<index], suffix = f[0][index...]
                guard suffix.utf8.count <= 24, let committed = pairCosts[.init(text: String(head + prefix))],
                      pairCosts[.init(text: String(tail + suffix))] != nil,
                      !writtenReadings.contains(head + suffix) else { continue }
                guard let joint = Int(f[3]), let remaining = Int32(exactly: joint - committed + Replay.wholeChoiceBonus)
                else { continue }
                let alias = "\(head)\(suffix)\t\(f[1])\t\(f[2])\t\(max(0, remaining))\t\(f[4])"
                rows.append(alias[...])
            }
        }
        rows.sort { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        var bytes = Data("TIR1".utf8)
        var offset = 16 + romaji.count + costs.count + (rows.count + 1) * 4
        guard offset + rows.reduce(0, { $0 + $1.utf8.count }) <= UInt32.max else { throw corrupt }
        bytes.put(UInt32(rows.count))
        bytes.put(UInt32(width))
        bytes.put(UInt32(romaji.count))
        bytes.append(romaji)
        bytes.append(costs)
        for row in rows {
            bytes.put(UInt32(offset))
            offset += row.utf8.count
        }
        bytes.put(UInt32(offset))
        for row in rows { bytes.append(contentsOf: row.utf8) }
        try bytes.write(to: output, options: .atomic)
    }
}

private extension Data {
    func integer(_ offset: Int) -> Int {
        withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self))) }
    }

    mutating func put(_ n: UInt32) {
        Swift.withUnsafeBytes(of: n.littleEndian) { append(contentsOf: $0) }
    }
}
