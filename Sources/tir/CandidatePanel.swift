import AppKit
import InputMethodKit
import TirCore

@MainActor
final class CandidatePanel {
    private let window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: true)

    init() {
        window.level = .popUpMenu
        window.hasShadow = true
        window.ignoresMouseEvents = true
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    func hide() { window.orderOut(nil) }

    func show(_ composition: Composition, client: IMKTextInput, notes: [String: String], original: String?) {
        guard !composition.lazyChoices.isEmpty else { return hide() }
        var caret = NSRect.zero
        _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &caret)
        if caret == .zero { caret.origin = NSEvent.mouseLocation }
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(caret.origin) }) ?? NSScreen.main
        else { return hide() }
        let frame = screen.visibleFrame
        let stack = Self.rows(composition, width: frame.width, notes: notes, original: original)
        window.contentView = stack
        let size = stack.fittingSize
        let below = caret.minY - size.height - 3
        let x = max(frame.minX, min(caret.minX, frame.maxX - size.width))
        let y = below >= frame.minY ? below : min(frame.maxY - size.height, caret.maxY + 3)
        window.setFrame(NSRect(origin: NSPoint(x: x, y: y), size: size), display: true)
        window.orderFrontRegardless()
    }

    static func rows(_ composition: Composition, width: CGFloat, notes: [String: String], original: String?) -> NSStackView {
        let choices = composition.lazyChoices
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        stack.edgeInsets = NSEdgeInsets(top: 6, left: 8, bottom: 6, right: 8)
        let pageSize = Composition.pageSize
        let start = composition.selected / pageSize * pageSize
        for index in start..<min(start + pageSize, choices.count) {
            let text = choices[index]
            let prefix = "\(index - start + 1)   "
            let label = NSTextField(labelWithString: prefix + text + (notes[text].map { "     \($0)" } ?? ""))
            label.font = .systemFont(ofSize: 15)
            label.maximumNumberOfLines = 2
            label.preferredMaxLayoutWidth = min(640, width - 32)
            label.lineBreakMode = .byTruncatingTail
            if index == composition.selected {
                label.drawsBackground = true
                label.backgroundColor = .selectedContentBackgroundColor
                label.textColor = .alternateSelectedControlTextColor
            }
            if let original, choices.count == 2, choices.last == original,
               let correction = choices.first, correction.count <= 1024, original.count <= 512 {
                let marked = NSMutableAttributedString(attributedString: label.attributedStringValue)
                let other = text == original ? correction : original
                for change in text.difference(from: other).insertions {
                    if case let .insert(offset, _, _) = change {
                        let i = text.index(text.startIndex, offsetBy: offset)
                        let range = NSRange(location: prefix.utf16.count + text[..<i].utf16.count,
                                            length: String(text[i]).utf16.count)
                        marked.addAttribute(.underlineStyle, value: NSUnderlineStyle.thick.rawValue, range: range)
                    }
                }
                label.attributedStringValue = marked
            }
            stack.addArrangedSubview(label)
        }
        let pages = composition.pageCount
        if pages > 1 {
            let page = start / pageSize + 1
            let indicator = NSTextField(labelWithString: "\(page) / \(pages)")
            indicator.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            indicator.textColor = .secondaryLabelColor
            indicator.setAccessibilityLabel("全\(pages)ページ中\(page)ページ目")
            stack.addArrangedSubview(indicator)
        }
        return stack
    }
}
