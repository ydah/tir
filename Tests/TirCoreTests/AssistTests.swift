import Testing
import TirCore

@Test func proofreadingKeepsOriginalWhitespace() throws {
    let original = "\u{3000}\t\r\nI saw teh report!  \r\n\u{00a0}"
    let corrected = "\u{3000}\t\r\nI saw the report!  \r\n\u{00a0}"
    let response = try #require(Response(proofread: original, correction: " I saw the report!\n"))
    #expect(response.suggestions == [corrected, original])
    #expect(response.translations == [corrected: "校正案", original: "原文"])
    #expect(Response(proofread: corrected, correction: "I saw the report!") == nil)
    #expect(Response(proofread: original, correction: "\t\r\n\u{3000}") == nil)
    #expect(Response(proofread: "\t\r\n\u{3000}", correction: "A sentence.") == nil)
}
