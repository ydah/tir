import Foundation
import Testing
@testable import tir

private func caret(_ location: Int) -> NSRange { NSRange(location: location, length: 0) }

@Test func surroundingTextResumesAcrossAdjacentCleanInsertions() {
    var text = SurroundingTextRange()
    #expect(text.preceding(caret(12), count: 48) == NSRange(location: 0, length: 12))

    text.restrict()
    #expect(text.preceding(caret(12), count: 48) == nil)
    text.recordInsertion("🙂", endingAt: 14)
    text.recordInsertion("あ", endingAt: 15)
    #expect(text.preceding(caret(15), count: 48) == NSRange(location: 12, length: 3))
    #expect(text.preceding(caret(15), count: 1, endingAt: 15) == NSRange(location: 14, length: 1))
    #expect(text.preceding(caret(14), count: 1, endingAt: 15) == nil)
    #expect(text.preceding(caret(12), count: 48) == nil)

    text.recordInsertion("ab", endingAt: 24)
    #expect(text.preceding(caret(24), count: 512) == NSRange(location: 22, length: 2))
}

@Test func surroundingTextLosesItsRangeWhenTheHostPositionIsUnavailable() {
    var text = SurroundingTextRange()
    text.invalidate()
    #expect(text.preceding(caret(4), count: 48) == NSRange(location: 0, length: 4))
    text.restrict()
    text.recordInsertion("ab", endingAt: 6)
    #expect(text.preceding(caret(NSNotFound), count: 48) == nil)
    #expect(text.preceding(NSRange(location: 6, length: 1), count: 48) == nil)

    text.recordInsertion("ab", endingAt: NSNotFound)
    #expect(text.preceding(caret(6), count: 48) == nil)
    text.recordInsertion("ab", endingAt: 8)
    #expect(text.preceding(caret(8), count: 48) == NSRange(location: 6, length: 2))
    text.invalidate()
    #expect(text.preceding(caret(8), count: 48) == nil)
}
