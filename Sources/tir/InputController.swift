import AppKit
import Carbon
import NaturalLanguage
@preconcurrency import InputMethodKit
import TirCore
import TirNeural

// IMK's Objective-C callbacks are unannotated. Only access session state on the main actor.
@MainActor
final class InputController: IMKInputController, @unchecked Sendable {
    private static let settings: Settings = {
        let url = Settings.directory.appending(path: "settings.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return Settings() }
        do { return try JSONDecoder().decode(Settings.self, from: Data(contentsOf: url)) }
        catch {
            logger.error("Invalid settings.json. Disabling context and assistance.")
            privateMode = true
            return Settings()
        }
    }()
    private static var privateMode = false
    private static let base = Engine.configured()
    private static let preferences = (try? JSONDecoder().decode(Replay.Preferences.self,
        from: Data(contentsOf: Settings.directory.appending(path: "preferences.json")))) ?? [:]
    private lazy var engine: Engine = {
        var engine = Self.base
        let id = client()?.bundleIdentifier() ?? ""
        engine.englishBias = min(10000, max(-10000, Self.settings.englishBias?[id] ?? 0))
        return engine
    }()
    private lazy var state: Composition = {
        personalization = .inactive
        return Composition(engine: engine, live: Self.settings.live == true,
                           autoCommit: Self.settings.autoCommit ?? true,
                           eagerPreviewCandidates: Self.settings.neural == true)
    }()
    private enum Personalization { case uninitialized, inactive, active }
    private var personalization = Personalization.uninitialized
    private lazy var panel = CandidatePanel()
    private let assistant = Assistant()
    private var ranking: Task<Void, Never>?
    private var notes: [String: String] = [:]
    private var last: (raw: String, text: String, end: Int)?
    private var replacing: String?
    private var privateDraft = false
    private var surroundingText = SurroundingTextRange()
    private let noRange = NSRange(location: NSNotFound, length: 0)

    private var allowed: Bool { !privateDraft && permitsPersonalization }

    private var permitsPersonalization: Bool {
        guard !IsSecureEventInputEnabled() else { return false }
        return Self.settings.allows(client()?.bundleIdentifier(), secure: false, privateMode: Self.privateMode)
    }

    private func cancelPending() {
        ranking?.cancel()
        assistant.cancel()
    }

    @discardableResult
    private func discardPersonalization(protectingInput: Bool = false) -> Bool {
        if personalization != .uninitialized, !state.raw.isEmpty { privateDraft = true }
        if protectingInput || privateDraft { surroundingText.restrict() }
        last = nil
        notes.removeAll()
        guard personalization == .active else { return false }
        personalization = .inactive
        return state.discardPersonalization()
    }

    private func permitsClientInput() -> Bool {
        guard !IsSecureEventInputEnabled() else {
            discardPersonalization(protectingInput: true)
            panel.hide()
            return false
        }
        return true
    }

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event, event.type == .keyDown, sender is IMKTextInput, Thread.isMainThread else { return false }
        guard let (keys, choosing) = MainActor.assumeIsolated({ () -> ([String: String], Bool)? in
            cancelPending()
            guard permitsClientInput() else { return nil }
            return (Self.settings.keys ?? [:], !state.lazyChoices.isEmpty)
        }) else { return false }
        let action = Action.parse(event, keys: keys, choosing: choosing)
        return MainActor.assumeIsolated {
            guard let client = client() else { return false }
            let isProtected = !allowed
            if isProtected, discardPersonalization(protectingInput: true) { render(client) }
            guard let action else { return false }
            switch action {
            case .input(let key):
                if isProtected, state.commitsBeforeTyping(key), permitsPersonalization {
                    return input(.enter, client, isProtected: true, then: key)
                }
                return input(key, client, isProtected: isProtected)
            case .undo:
                guard canReplace(client), let last, !last.raw.isEmpty else { return false }
                return reopen(client, original: last.text, end: last.end) {
                    state.restore(last.raw)
                    return true
                }
            case .translate:
                guard allowed, state.editCaret == nil, !state.isProofreading else { return false }
                let text = state.finalizedText
                guard !text.isEmpty else { return false }
                run(.translate(text))
            case .proofread:
                guard canReplace(client), let (text, end) = preceding(client, count: 512) else { return false }
                let tokenizer = NLTokenizer(unit: .sentence)
                tokenizer.string = text
                guard let range = tokenizer.tokens(for: text.startIndex..<text.endIndex).last,
                      (range.lowerBound != text.startIndex || end <= text.utf16.count) else { return false }
                let sentence = String(text[range])
                guard !sentence.isEmpty, text.hasSuffix(sentence), sentence.contains(where: { $0.isASCII && $0.isLetter })
                else { return false }
                run(.proofread(sentence), original: (sentence, end))
            }
            return true
        }
    }

    private func input(_ key: Key, _ client: IMKTextInput, isProtected: Bool, then nextKey: Key? = nil) -> Bool {
        let raw = state.raw
        let proofreading = state.isProofreading
        privateDraft = isProtected
        defer { if privateDraft, state.raw.isEmpty { privateDraft = false } }
        if raw.isEmpty, !state.isDirect, !privateDraft, case .text = key {
            personalization = .active
            state.sessionLearning = Self.settings.sessionLearning == true
            state.preferences = Self.preferences
            state.context = preceding(client, count: 48)?.0 ?? String((last?.text ?? "").suffix(48))
        }
        if let original = replacing,
           (key == .escape && !state.hasChoicesBeforeSuggestion) || (key == .backspace && proofreading) {
            state.cancelRestore()
            replacing = nil
            notes.removeAll()
            client.insertText(original, replacementRange: noRange)
            panel.hide()
            return true
        }
        let opening = key == .space && state.lazyChoices.isEmpty
        guard let committed = state.handle(key) else { return false }
        if state.lazyChoices.isEmpty || state.raw != raw || key == .escape || key == .backspace { notes.removeAll() }
        if state.raw.isEmpty || !committed.isEmpty { replacing = nil }
        if !committed.isEmpty {
            let generation = state.generation
            client.insertText(committed, replacementRange: noRange)
            guard state.generation == generation, self.client() === client as AnyObject else {
                return nextKey == nil
            }
            if !isProtected, allowed {
                personalization = .active
                let end = state.raw.isEmpty || surroundingText.isRestricted ? client.selectedRange().location : NSNotFound
                last = state.raw.isEmpty && !proofreading ? (raw, committed, end) : nil
                surroundingText.recordInsertion(committed, endingAt: end)
                state.context = String(committed.suffix(48))
            }
        }
        if let nextKey {
            guard permitsClientInput() else { return false }
            return input(nextKey, client, isProtected: !permitsPersonalization)
        }
        if !state.raw.isEmpty || (committed.isEmpty && !raw.isEmpty) { render(client) }
        else { panel.hide() }
        if opening, allowed, Self.settings.idleSearch == true,
           (Composition.pageSize..<Composition.searchLimit).contains(state.candidates.count) {
            run(.search(raw: state.raw, context: state.context, bias: engine.englishBias))
        } else if allowed, state.editCaret == nil, !state.raw.isEmpty, state.lazyChoices.isEmpty {
            let generation = state.generation, keys = state.raw, context = state.context
            if Self.settings.neural == true, !context.isEmpty {
                let paths = state.candidates
                ranking = Task { [weak self] in
                    let ranked = await Reranker.shared.rank(paths, context: context)
                    guard let self, !Task.isCancelled, self.allowed, self.state.generation == generation,
                          ranked != paths, let client = self.client() else { return }
                    self.state.offer(ranked, generation: generation, rerankingPreview: true)
                    self.render(client)
                }
            }
            if Self.settings.idleSearch == true {
                run(.search(raw: keys, context: context, bias: engine.englishBias), delay: .milliseconds(120))
            }
        }
        return true
    }

    private func render(_ client: IMKTextInput, replacing range: NSRange? = nil) {
        let text = NSMutableAttributedString(string: state.marked, attributes: [.underlineStyle: NSUnderlineStyle.single.rawValue])
        if let highlight = state.highlight {
            text.addAttribute(.underlineStyle, value: NSUnderlineStyle.thick.rawValue, range: highlight)
        }
        client.setMarkedText(text, selectionRange: NSRange(location: state.editCaret ?? text.length, length: 0),
                             replacementRange: range ?? noRange)
        panel.show(state, client: client, notes: notes, original: replacing)
    }

    private func preceding(_ client: IMKTextInput, count: Int, endingAt end: Int? = nil) -> (String, Int)? {
        guard surroundingText.canRead,
              let range = surroundingText.preceding(client.selectedRange(), count: count, endingAt: end),
              let text = client.attributedSubstring(from: range), text.length == range.length else { return nil }
        return (text.string, range.upperBound)
    }

    private func canReplace(_ client: IMKTextInput) -> Bool {
        allowed && !state.isDirect && state.raw.isEmpty &&
            Self.settings.reconversionApps?.contains(client.bundleIdentifier() ?? "") == true
    }

    private func reopen(_ client: IMKTextInput, original: String, end: Int, prepare: () -> Bool) -> Bool {
        let length = original.utf16.count
        guard canReplace(client), end >= length, let (actual, _) = preceding(client, count: length, endingAt: end),
              actual == original, prepare() else { return false }
        replacing = original
        last = nil
        render(client, replacing: NSRange(location: end - length, length: length))
        return true
    }

    private func run(_ request: Request, delay: Duration = .zero, original: (String, Int)? = nil) {
        personalization = .active
        let generation = state.generation
        assistant.start(request, delay: delay, allowed: { [weak self] in
            self?.allowed == true && self?.state.generation == generation
        }) { [weak self] response in
            guard let self, let client = self.client() else { return }
            if let (text, end) = original {
                _ = self.reopen(client, original: text, end: end) {
                    guard self.state.proofread(text, suggestions: response.suggestions) else { return false }
                    self.notes = response.translations
                    return true
                }
                return
            }
            if !response.suggestions.isEmpty {
                self.notes = response.translations
                self.state.suggest(response.suggestions, generation: self.state.generation)
            } else if !self.state.lazyChoices.isEmpty {
                let pages = self.state.pageCount
                self.state.extend(response.candidates, generation: generation)
                if self.state.pageCount != pages {
                    self.panel.show(self.state, client: client, notes: self.notes, original: self.replacing)
                }
                return
            } else {
                self.state.offer(response.candidates, generation: generation)
            }
            self.render(client)
        }
    }

    override func commitComposition(_ sender: Any!) {
        guard Thread.isMainThread else { return }
        MainActor.assumeIsolated {
            cancelPending()
            guard permitsClientInput() else { return }
            let isProtected = !allowed
            if isProtected { discardPersonalization() }
            if let client = client(), !state.raw.isEmpty {
                _ = input(state.isProofreading ? .escape : .enter, client, isProtected: isProtected)
            }
            panel.hide()
        }
    }

    override func deactivateServer(_ sender: Any!) {
        guard Thread.isMainThread else { return }
        commitComposition(sender)
        MainActor.assumeIsolated {
            if personalization != .uninitialized { state.reset() }
            privateDraft = false
            surroundingText.invalidate()
            discardPersonalization()
            replacing = nil
        }
    }

    override func setValue(_ value: Any!, forTag tag: Int, client sender: Any!) {
        guard Thread.isMainThread, tag == kTextServiceInputModePropertyTag, let mode = value as? String else {
            super.setValue(value, forTag: tag, client: sender)
            return
        }
        MainActor.assumeIsolated {
            cancelPending()
            guard permitsClientInput() else { return }
            let isProtected = !allowed
            if isProtected { discardPersonalization() }
            if let client = client() {
                _ = input(mode.hasSuffix(".Roman") ? .direct : .japanese, client, isProtected: isProtected)
            }
        }
    }

    override func menu() -> NSMenu! {
        guard Thread.isMainThread else { return nil }
        nonisolated(unsafe) var result: NSMenu?
        MainActor.assumeIsolated {
            let menu = NSMenu()
            let item = menu.addItem(withTitle: "プライベートモード", action: #selector(togglePrivate(_:)), keyEquivalent: "")
            item.target = self
            item.state = Self.privateMode ? .on : .off
            result = menu
        }
        return result
    }

    @objc private func togglePrivate(_ sender: Any?) {
        Self.privateMode.toggle()
        cancelPending()
        guard permitsClientInput() else { return }
        let needsRender = discardPersonalization()
        if replacing != nil, state.isProofreading, let client = client() {
            _ = input(.escape, client, isProtected: true)
        } else if needsRender, let client = client() {
            render(client)
        }
    }
}

struct SurroundingTextRange {
    private var clean: Range<Int>?
    var isRestricted: Bool { clean != nil }
    var canRead: Bool { clean?.isEmpty != true }

    mutating func restrict() { clean = 0..<0 }

    mutating func invalidate() {
        if isRestricted { restrict() }
    }

    mutating func recordInsertion(_ text: String, endingAt end: Int) {
        guard let clean else { return }
        let length = text.utf16.count
        guard end != NSNotFound, end >= length else {
            restrict()
            return
        }
        let start = end - length
        self.clean = (clean.upperBound == start ? clean.lowerBound : start)..<end
    }

    func preceding(_ cursor: NSRange, count: Int, endingAt end: Int? = nil) -> NSRange? {
        let location = cursor.location
        guard location != NSNotFound, cursor.length == 0, end == nil || location == end else { return nil }
        if let clean, location != clean.upperBound { return nil }
        let length = min(count, clean?.count ?? location)
        guard length > 0 else { return nil }
        return NSRange(location: location - length, length: length)
    }
}
