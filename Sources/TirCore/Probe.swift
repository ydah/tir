public enum Probe {
    public static func output(for text: String?) -> String? {
        guard let text, !text.isEmpty, text.utf8.allSatisfy({ (0x21...0x7E).contains($0) }) else {
            return nil
        }
        return text.map { "[\($0)]" }.joined()
    }
}
