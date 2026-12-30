import AppKit
import TirCore

enum Action: Equatable {
    case input(Key), undo, translate, proofread

    static let defaults: [String: Action] = [
        "space": .input(.space), "return": .input(.enter), "escape": .input(.escape),
        "delete": .input(.backspace), "left": .input(.left), "right": .input(.right),
        "shift+left": .input(.shrink), "shift+right": .input(.expand),
        "ctrl+b": .input(.backward), "ctrl+f": .input(.forward),
        "ctrl+a": .input(.start), "ctrl+e": .input(.end),
        "ctrl+d": .input(.forwardDelete), "forwarddelete": .input(.forwardDelete),
        "up": .input(.up), "down": .input(.down), "tab": .input(.tab),
        "pageup": .input(.pageUp), "pagedown": .input(.pageDown),
        "kana": .input(.japanese), "eisu": .input(.direct),
        "f6": .input(.function(6)), "f7": .input(.function(7)), "f8": .input(.function(8)),
        "f9": .input(.function(9)), "f10": .input(.function(10)),
        "ctrl+delete": .undo, "ctrl+t": .translate, "ctrl+shift+r": .proofread,
    ]

    private static let names: [UInt16: String] = [
        49: "space", 36: "return", 76: "return", 53: "escape", 51: "delete", 48: "tab",
        123: "left", 124: "right", 125: "down", 126: "up", 102: "eisu", 104: "kana",
        116: "pageup", 121: "pagedown", 117: "forwarddelete",
        97: "f6", 98: "f7", 100: "f8", 101: "f9", 109: "f10",
    ]

    static func parse(_ event: NSEvent, keys: [String: String], choosing: Bool = false) -> Action? {
        let flags = event.modifierFlags
        guard event.type == .keyDown, flags.intersection([.command, .option]).isEmpty else { return nil }
        let name = names[event.keyCode] ?? event.charactersIgnoringModifiers?.lowercased() ?? ""
        let chord = (flags.contains(.control) ? "ctrl+" : "") + (flags.contains(.shift) ? "shift+" : "") + name
        if let mapping = keys[chord] { return defaults[mapping] }
        if choosing {
            if chord == "shift+space" || chord == "ctrl+p" { return .input(.up) }
            if chord == "ctrl+n" { return .input(.down) }
        }
        if let action = defaults[chord] { return action }
        guard !flags.contains(.control), let value = event.characters, Probe.accepts(value) else { return nil }
        return .input(.text(value))
    }
}
