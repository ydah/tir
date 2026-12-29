import Testing
import TirCore

@Test func marksEachPrintableASCIICharacter() {
    #expect(Probe.output(for: "abc") == "[a][b][c]")
    #expect(Probe.output(for: "!A0~") == "[!][A][0][~]")
}

@Test(arguments: [nil, "", " ", "\r", "\t", "\u{7F}", "\u{F702}", "あ", "a b", "bあ"])
func passesThroughUnsupportedText(_ text: String?) {
    #expect(Probe.output(for: text) == nil)
}
