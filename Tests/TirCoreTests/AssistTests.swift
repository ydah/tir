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

@Test func spellingSuggestionsOnlyReplaceWholeWordsWithoutAModel() throws {
    let original = "\tTeh  report I recieved isn’t thier copy.\r\n"
    let fixed = "\tThe  report I received isn’t their copy.\r\n"
    let response = try #require(Response(proofread: original, correction: nil))
    #expect(response.suggestions == [fixed, original])
    #expect(response.translations == [fixed: "校正案", original: "原文"])
    #expect(Response(proofread: original, correction: original) == nil)
    #expect(Response(proofread: original, correction: "Another sentence.")?.suggestions.first
            == "\tAnother sentence.\r\n")

    for text in ["teh.", "I met Teh.", "Check TEH now.", "We use the tir app.", "Let's use teh_flag.",
                 "Open teh.md", "Read /tmp/teh", "See https://teh.dev", "Mail a@teh.com", "let teh = x",
                 "Please read `teh`.", "This is teh's project.", "Check teh2 here.", "日本語 teh text"] {
        #expect(Response(proofread: text, correction: nil) == nil, "\(text)")
    }
}
