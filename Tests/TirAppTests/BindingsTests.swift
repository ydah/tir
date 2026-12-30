import TirNeural
import AppKit
import Testing
import TirCore
@testable import tir

@Test @MainActor func routesOnlySupportedKeys() throws {
    func key(_ code: UInt16, _ text: String, _ flags: NSEvent.ModifierFlags = [],
             _ keys: [String: String] = [:]) throws -> Action? {
        let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
            timestamp: 0, windowNumber: 0, context: nil, characters: text, charactersIgnoringModifiers: text,
            isARepeat: false, keyCode: code))
        return Action.parse(event, keys: keys)
    }
    #expect(try key(8, "c", .command) == nil)
    #expect(try key(8, "c", .option) == nil)
    #expect(try key(8, "c", .control) == nil)
    #expect(try key(0, "A", .shift) == .input(.text("A")))
    #expect(try key(0, "!A0~") == .input(.text("!A0~")))
    #expect(try key(0, "a b") == nil)
    #expect(try key(0, "aあ") == nil)
    #expect(try key(102, "") == .input(.direct))
    #expect(try key(104, "") == .input(.japanese))
    #expect(try key(49, " ") == .input(.space))
    #expect(try key(124, "", .shift) == .input(.expand))
    #expect(try key(116, "", .function) == .input(.pageUp))
    #expect(try key(121, "", .function) == .input(.pageDown))
    #expect(try key(11, "b", .control) == .input(.backward))
    #expect(try key(3, "f", .control) == .input(.forward))
    #expect(try key(0, "a", .control) == .input(.start))
    #expect(try key(14, "e", .control) == .input(.end))
    #expect(try key(2, "d", .control) == .input(.forwardDelete))
    #expect(try key(117, "", .function) == .input(.forwardDelete))
    #expect(try key(11, "b", [.control, .command]) == nil)
    #expect(try key(0, "a", [.control, .option]) == nil)
    #expect(try key(11, "b", .control, ["ctrl+b":"f6"]) == .input(.function(6)))
    #expect(try key(17, "t", .control) == .translate)
    #expect(try key(15, "r", [.control, .shift]) == .proofread)
    #expect(try key(51, "", .control) == .undo)
    #expect(try key(8, "c", .control, ["ctrl+c":"f10"]) == .input(.function(10)))
}

@Test @MainActor func candidateShortcutsOnlyNavigateAnOpenList() throws {
    let shortcuts: [(UInt16, String, String, NSEvent.ModifierFlags, Key)] = [
        (49, " ", " ", .shift, .up),
        (35, "\u{10}", "p", .control, .up),
        (45, "\u{0e}", "n", .control, .down),
    ]
    let keys = ["shift+space": "f6", "ctrl+p": "f6", "ctrl+n": "f6"]
    for (code, text, name, flags, move) in shortcuts {
        let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
            timestamp: 0, windowNumber: 0, context: nil, characters: text, charactersIgnoringModifiers: name,
            isARepeat: false, keyCode: code))
        #expect(Action.parse(event, keys: [:]) == nil)
        #expect(Action.parse(event, keys: [:], choosing: true) == .input(move))
        #expect(Action.parse(event, keys: keys, choosing: true) == .input(.function(6)))
        #expect(Action.parse(event, keys: keys) == .input(.function(6)))
    }
}

@Test func dictionaryIsUsedWhenNeuralScoringHasNoContext() async {
    let candidates = Engine().candidates("kyou")
    let actual = await Reranker.shared.rank(candidates, context: "")
    #expect(actual == candidates)
}
