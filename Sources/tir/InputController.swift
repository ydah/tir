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
    private let noRange = NSRange(location: NSNotFound, length: 0)

    private var allowed: Bool {
        guard !IsSecureEventInputEnabled() else { return false }
        return Self.settings.allows(client()?.bundleIdentifier(), secure: false, privateMode: Self.privateMode)
    }

    private func cancelPending() {
        ranking?.cancel()
        assistant.cancel()
    }

    @discardableResult
    private func discardPersonalization() -> Bool {
        last = nil
        notes.removeAll()
        guard personalization == .active else { return false }
        personalization = .inactive
        return state.discardPersonalization()
    }

    private func permitsClientInput() -> Bool {
        guard !IsSecureEventInputEnabled() else {
            discardPersonalization()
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
            if !allowed, discardPersonalization() { render(client) }
            guard let action else { return false }
            switch action {
            case .input(let key): return input(key, client)
            case .undo:
                guard canReplace(client), let last, !last.raw.isEmpty else { return false }
                return reopen(client, original: last.text, end: last.end, raw: last.raw)
            case .translate:
                guard allowed, state.editCaret == nil else { return false }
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

    private func input(_ key: Key, _ client: IMKTextInput) -> Bool {
        let raw = state.raw
        if raw.isEmpty, !state.isDirect, allowed, case .text = key {
            personalization = .active
            state.sessionLearning = Self.settings.sessionLearning == true
            state.preferences = Self.preferences
            state.context = preceding(client, count: 48)?.0 ?? String((last?.text ?? "").suffix(48))
        }
        if key == .escape, let original = replacing {
            state.cancelRestore()
            replacing = nil
            client.insertText(original, replacementRange: noRange)
            panel.hide()
            return true
        }
        let opening = key == .space && state.lazyChoices.isEmpty
        guard let committed = state.handle(key) else { return false }
        if state.lazyChoices.isEmpty || state.raw != raw { notes.removeAll() }
        if state.raw.isEmpty || !committed.isEmpty { replacing = nil }
        if !committed.isEmpty {
            client.insertText(committed, replacementRange: noRange)
            if allowed {
                personalization = .active
                last = state.raw.isEmpty ? (raw, committed, client.selectedRange().location) : nil
                state.context = String(committed.suffix(48))
            }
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
                          let client = self.client() else { return }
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

    private func preceding(_ client: IMKTextInput, count: Int) -> (String, Int)? {
        let cursor = client.selectedRange()
        guard cursor.location != NSNotFound, cursor.location > 0, cursor.length == 0 else { return nil }
        let length = min(count, cursor.location)
        let range = NSRange(location: cursor.location - length, length: length)
        guard let text = client.attributedSubstring(from: range), text.length == length else { return nil }
        return (text.string, cursor.location)
    }

    private func canReplace(_ client: IMKTextInput) -> Bool {
        allowed && !state.isDirect && state.raw.isEmpty &&
            Self.settings.reconversionApps?.contains(client.bundleIdentifier() ?? "") == true
    }

    private func reopen(_ client: IMKTextInput, original: String, end: Int, raw: String, undo: Bool = true) -> Bool {
        let length = original.utf16.count
        guard canReplace(client), let (actual, cursor) = preceding(client, count: length),
              actual == original, end == cursor, end >= length else { return false }
        replacing = original
        last = nil
        state.restore(raw, undo: undo)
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
            if let (text, end) = original, !self.reopen(client, original: text, end: end, raw: text, undo: false) { return }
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
            if !allowed { discardPersonalization() }
            if let client = client(), !state.raw.isEmpty {
                _ = input(.enter, client)
            }
            panel.hide()
        }
    }

    override func deactivateServer(_ sender: Any!) {
        guard Thread.isMainThread else { return }
        commitComposition(sender)
        MainActor.assumeIsolated {
            if personalization != .uninitialized { state.reset() }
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
            if !allowed { discardPersonalization() }
            if let client = client() { _ = input(mode.hasSuffix(".Roman") ? .direct : .japanese, client) }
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
        if discardPersonalization(), let client = client() { render(client) }
    }
}
