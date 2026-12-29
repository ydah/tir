import Foundation
import KanaKanjiConverterModuleWithDefaultDictionary
import TirCore

guard CommandLine.arguments.count <= 2 else {
    FileHandle.standardError.write(Data("Usage: Baseline [zenz-v3.gguf]\n".utf8))
    exit(64)
}
let model = CommandLine.arguments.dropFirst().first.map { URL(filePath: $0) }
let converter = KanaKanjiConverter.withDefaultDictionary()
let storage = URL.temporaryDirectory.appending(path: UUID().uuidString)
try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: false)
defer { try? FileManager.default.removeItem(at: storage) }
var options = ConvertRequestOptions(
    requireJapanesePrediction: .disabled,
    requireEnglishPrediction: .disabled,
    keyboardLanguage: .ja_JP,
    learningType: .nothing,
    memoryDirectoryURL: storage,
    sharedContainerURL: storage,
    textReplacer: .withDefaultEmojiDictionary(),
    specialCandidateProviders: KanaKanjiConverter.defaultSpecialCandidateProviders,
    metadata: nil
)
if let model { try model.checkResourceIsReachable() }
let report = try Benchmark.run(directory: URL(filePath: "Bench")) { reading, context in
    if let model {
        options.zenzaiMode = .on(
            weight: model, personalizationMode: nil,
            versionDependentMode: .v3(.init(leftSideContext: context))
        )
    }
    var text = ComposingText()
    text.insertAtCursorPosition(reading, inputStyle: .direct)
    defer { converter.stopComposition() }
    return converter.requestCandidates(text, options: options).mainResults.first?.text
}
if let model, converter.zenzStatus != "load \(model.absoluteString)" {
    FileHandle.standardError.write(Data("Zenzai load failed. \(converter.zenzStatus)\n".utf8))
    exit(1)
}
print("AzooKeyKanaKanjiConverter Zenzai \(model?.lastPathComponent ?? "off")")
print(report)
