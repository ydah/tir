public enum Probe {
    package static func accepts(_ text: String) -> Bool {
        !text.isEmpty && text.utf8.allSatisfy { (0x21...0x7E).contains($0) }
    }

    public static func output(for text: String?) -> String? {
        guard let text, accepts(text) else { return nil }
        return text.map { "[\($0)]" }.joined()
    }
}
