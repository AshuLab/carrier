import AppKit
import SwiftUI

/// The native command line: an NSTextView in the terminal's font, bound to `session.inputText`.
/// Enter runs, Shift+Enter breaks the line; ↑ on the first line and ↓ on the last walk the history (only the commands
/// starting with what was typed), Ctrl+R opens the history list and Tab completes (`InputMenuView` shows the list),
/// → at the end takes the suggestion (⌥→ a word of it). Composition (IME), dead keys, undo and the system's text
/// editing come with it.
/// The host draws everything around it (path, status, placeholder).
public struct CommandEditor: NSViewRepresentable {
    public let session: TerminalSession
    /// Lines it grows to before scrolling; nil is `configuration.input.editorMaxLines`, the setting.
    public var maxLines: Int?

    public init(session: TerminalSession, maxLines: Int? = nil) {
        self.session = session
        self.maxLines = maxLines
    }

    public func makeCoordinator() -> Coordinator { Coordinator(session: session) }

    public func makeNSView(context: Context) -> NSScrollView {
        let text = CommandTextView()
        text.session = session
        text.delegate = context.coordinator
        text.isRichText = false
        text.allowsUndo = true
        text.drawsBackground = false
        text.isAutomaticQuoteSubstitutionEnabled = false
        text.isAutomaticDashSubstitutionEnabled = false
        text.isAutomaticTextReplacementEnabled = false
        text.isAutomaticSpellingCorrectionEnabled = false
        text.isContinuousSpellCheckingEnabled = false
        text.isGrammarCheckingEnabled = false
        text.smartInsertDeleteEnabled = false
        text.textContainerInset = .zero
        text.textContainer?.lineFragmentPadding = 0
        text.isVerticallyResizable = true
        text.isHorizontallyResizable = false
        text.autoresizingMask = [.width]
        text.textContainer?.widthTracksTextView = true
        text.setAccessibilityLabel("Command")

        let scroll = NSScrollView()
        scroll.documentView = text
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = false
        scroll.autohidesScrollers = true
        session.inputView = text
        apply(to: text)
        return scroll
    }

    public func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let text = scroll.documentView as? CommandTextView else { return }
        // The host can set `session.inputText` (a command to edit before running it): show it.
        apply(to: text)
        text.show(session.inputText)
    }

    public func sizeThatFits(_ proposal: ProposedViewSize, nsView scroll: NSScrollView, context: Context) -> CGSize? {
        guard let text = scroll.documentView as? NSTextView, let manager = text.layoutManager, let container = text.textContainer else { return nil }
        let width = proposal.width ?? scroll.frame.width
        container.containerSize = CGSize(width: max(width, 1), height: .greatestFiniteMagnitude)
        manager.ensureLayout(for: container)
        let line = lineHeight(text)
        let used = max(manager.usedRect(for: container).height, line)
        return CGSize(width: width, height: Self.height(used: used, line: line, maxLines: maxLines ?? session.configuration.input.editorMaxLines))
    }

    /// What the editor takes: its text's height, up to `maxLines` lines, a whole number of points.
    static func height(used: CGFloat, line: CGFloat, maxLines: Int) -> CGFloat { min(used, line * CGFloat(maxLines)).rounded(.up) }

    /// A line of the editor: the grid's row height for the same font and `appearance.lineHeight`, so the editor and the rows above it keep one rhythm.
    private func lineHeight(_ text: NSTextView) -> CGFloat {
        let font = text.font ?? .monospacedSystemFont(ofSize: 14, weight: .regular)
        return TerminalConfiguration.Appearance.rowHeight(natural: Self.naturalLineHeight(font), multiplier: session.configuration.appearance.lineHeight)
    }

    static func naturalLineHeight(_ font: NSFont) -> CGFloat { ceil(font.ascender - font.descender + font.leading) }

    /// The paragraph style and baseline offset that make a line `appearance.lineHeight` times the font's own, with the text in the middle of it:
    /// the text view puts the extra room above the text, so the baseline is raised by the half that belongs below.
    /// nil, nil at 1: the editor is drawn as it always was.
    static func lineStyle(_ font: NSFont, _ appearance: TerminalConfiguration.Appearance) -> (style: NSParagraphStyle?, offset: CGFloat, topInset: CGFloat) {
        let natural = naturalLineHeight(font)
        let row = TerminalConfiguration.Appearance.rowHeight(natural: natural, multiplier: appearance.lineHeight)
        guard row > natural else { return (nil, 0, 0) }
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = row
        style.maximumLineHeight = row
        let topInset = ((row - natural) / 2).rounded(.down)
        return (style, row - natural - topInset, topInset)
    }

    func apply(to text: CommandTextView) {
        let config = session.configuration
        let font = config.appearance.resolvedFont()
        if text.font != font { text.font = font }
        let ink = NSColor(cgColor: config.appearance.theme.foreground.cgColor) ?? .textColor
        text.textColor = ink
        text.insertionPointColor = NSColor(cgColor: (config.appearance.theme.cursor ?? config.appearance.theme.foreground).cgColor) ?? ink
        text.selectedTextAttributes = [.backgroundColor: NSColor(cgColor: config.appearance.theme.selection.cgColor) ?? .selectedTextBackgroundColor]
        // Thicken font: the same thin stroke the grid has, on what is typed and on what is already there.
        let stroke: NSColor? = config.appearance.thickenFont ? ink : nil
        let line = Self.lineStyle(font, config.appearance)
        var typing: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink]
        if let style = line.style { typing[.paragraphStyle] = style; typing[.baselineOffset] = line.offset }
        text.typingAttributes = typing.merging(stroke.map { [.strokeWidth: -FixedStyle.thickenStroke, .strokeColor: $0] } ?? [:]) { $1 }
        text.defaultParagraphStyle = line.style
        text.restyle(line.style, offset: line.offset, topInset: line.topInset)
        text.thicken(stroke)
        text.isEditable = session.isNativeInputActive
        text.suggestion = session.suggestion
        text.suggestionColor = Self.suggestionInk(ink, config.input)
        text.alphaValue = Self.editorAlpha(config.input, isActive: session.isNativeInputActive, showsRunning: session.showsRunning)
    }

    /// The autosuggestion after the cursor: the text's colour at `suggestionOpacity`.
    static func suggestionInk(_ ink: NSColor, _ input: TerminalConfiguration.Input) -> NSColor { ink.withAlphaComponent(input.suggestionOpacity) }

    /// The editor's opacity: dimmed to `inactiveOpacity` only once a command is visibly running and the keys go to it; a quick command leaves it as it was.
    static func editorAlpha(_ input: TerminalConfiguration.Input, isActive: Bool, showsRunning: Bool) -> CGFloat {
        isActive || showsRunning == false ? 1 : input.inactiveOpacity
    }

    public final class Coordinator: NSObject, NSTextViewDelegate {
        let session: TerminalSession
        init(session: TerminalSession) { self.session = session }

        public func textDidChange(_ notification: Notification) {
            guard let text = notification.object as? NSTextView else { return }
            if session.inputText != text.string { session.inputText = text.string }
        }
    }
}

/// The editor's keys that mean something to a terminal.
final class CommandTextView: NSTextView {
    weak var session: TerminalSession?

    override func becomeFirstResponder() -> Bool {
        defer { session?.focusMayHaveChanged() }
        return super.becomeFirstResponder()
    }

    override func resignFirstResponder() -> Bool {
        defer { session?.focusMayHaveChanged() }
        return super.resignFirstResponder()
    }

    /// The suggestion drawn after the text, dimmed; set by `CommandEditor` from `session.suggestion`.
    var suggestion: String? {
        didSet { if suggestion != oldValue { needsDisplay = true } }
    }
    var suggestionColor = NSColor.secondaryLabelColor

    /// The line height's style and offset on the text already in the editor, and the room it leaves above the text (for the suggestion).
    private var lineStyle: NSParagraphStyle?
    private var lineOffset: CGFloat = 0
    private(set) var lineTopInset: CGFloat = 0
    func restyle(_ style: NSParagraphStyle?, offset: CGFloat, topInset: CGFloat) {
        lineTopInset = topInset
        guard style != lineStyle || offset != lineOffset, let storage = textStorage else { return }
        lineStyle = style
        lineOffset = offset
        let all = NSRange(location: 0, length: storage.length)
        if let style {
            storage.addAttributes([.paragraphStyle: style, .baselineOffset: offset], range: all)
        } else {
            storage.removeAttribute(.paragraphStyle, range: all)
            storage.removeAttribute(.baselineOffset, range: all)
        }
    }

    /// The colour of the stroke that thickens the text, nil for none; the text already in the editor follows.
    private var strokeInk: NSColor?
    func thicken(_ ink: NSColor?) {
        guard ink != strokeInk, let storage = textStorage else { return }
        strokeInk = ink
        let all = NSRange(location: 0, length: storage.length)
        if let ink {
            storage.addAttributes([.strokeWidth: -FixedStyle.thickenStroke, .strokeColor: ink], range: all)
        } else {
            storage.removeAttribute(.strokeWidth, range: all)
            storage.removeAttribute(.strokeColor, range: all)
        }
    }

    /// Puts `text` in, cursor at the end, as one undoable edit: assigning `string` would leave the undo stack
    /// pointing at text that is gone, and ⌘Z would throw.
    func show(_ new: String) {
        guard string != new, let storage = textStorage else { return }
        let all = NSRange(location: 0, length: storage.length)
        guard shouldChangeText(in: all, replacementString: new) else { return }
        storage.replaceCharacters(in: all, with: NSAttributedString(string: new, attributes: typingAttributes))
        didChangeText()
        setSelectedRange(NSRange(location: (new as NSString).length, length: 0))
    }

    override func insertNewline(_ sender: Any?) {
        if let menu = session?.inputMenu {
            session?.acceptMenu()
            // Ctrl+R with nothing matching: Enter runs what is typed, as it would with no list.
            if menu.items.isEmpty { session?.submit() }
        } else if NSApp.currentEvent?.modifierFlags.contains(.shift) == true {
            super.insertNewline(sender)
        } else {
            session?.submit()
        }
    }

    /// Tab completes, and moves down an open completion list; on Ctrl+R's list it takes the match. Never a tab
    /// character: the shell's line has no use for one.
    override func insertTab(_ sender: Any?) {
        guard let session else { return }
        if session.inputMenu?.kind == .history {
            session.acceptMenu()
        } else if isAtEnd {
            session.complete()
        }
    }

    override func insertBacktab(_ sender: Any?) {
        if session?.inputMenu?.kind == .completion { session?.moveMenuSelection(by: -1) }
    }

    // NSTextView has no cancelOperation of its own to fall back to: Esc with no list does nothing.
    override func cancelOperation(_ sender: Any?) {
        session?.closeMenu()
    }

    override func moveUp(_ sender: Any?) {
        guard let session else { return super.moveUp(sender) }
        if let menu = session.inputMenu {
            // The history list has its newest item at the bottom; the completions read top-down.
            session.moveMenuSelection(by: menu.kind == .history ? 1 : -1)
        } else if isOnFirstLine == false || session.showOlderCommand() == false {
            super.moveUp(sender)
        }
    }

    override func moveDown(_ sender: Any?) {
        guard let session else { return super.moveDown(sender) }
        if let menu = session.inputMenu {
            session.moveMenuSelection(by: menu.kind == .history ? -1 : 1)
        } else if isOnLastLine == false || session.showNewerCommand() == false {
            super.moveDown(sender)
        }
    }

    // At the end of the line, the keys that would move past it take the suggestion instead, as in fish and Warp.
    override func moveRight(_ sender: Any?) { takeSuggestion(wholeLine: true) { super.moveRight(sender) } }
    override func moveWordRight(_ sender: Any?) { takeSuggestion(wholeLine: false) { super.moveWordRight(sender) } }
    override func moveToEndOfLine(_ sender: Any?) { takeSuggestion(wholeLine: true) { super.moveToEndOfLine(sender) } }
    override func moveToRightEndOfLine(_ sender: Any?) { takeSuggestion(wholeLine: true) { super.moveToRightEndOfLine(sender) } }
    override func moveToEndOfParagraph(_ sender: Any?) { takeSuggestion(wholeLine: true) { super.moveToEndOfParagraph(sender) } }

    private func takeSuggestion(wholeLine: Bool, otherwise: () -> Void) {
        if isAtEnd, session?.acceptSuggestion(wholeLine: wholeLine) == true { return }
        otherwise()
    }

    private var isAtEnd: Bool { selectedRange() == NSRange(location: (string as NSString).length, length: 0) }

    /// In a multi-line command, ↑/↓ move between its lines; only past the first or the last do they reach the history.
    private var isOnFirstLine: Bool { (string as NSString).substring(to: selectedRange().location).contains("\n") == false }
    private var isOnLastLine: Bool { (string as NSString).substring(from: NSMaxRange(selectedRange())).contains("\n") == false }

    // The suggestion shows only with the cursor at the end: a move away (or back) redraws it.
    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
        if suggestion != nil { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        drawSuggestion()
    }

    /// The suggestion's first line, right after the last character, only while the cursor is at the end.
    private func drawSuggestion() {
        guard let suggestion, suggestion.isEmpty == false, isAtEnd, string.isEmpty == false, string.hasSuffix("\n") == false,
              let manager = layoutManager, let container = textContainer else { return }
        let last = manager.glyphIndexForCharacter(at: (string as NSString).length - 1)
        let glyph = manager.boundingRect(forGlyphRange: NSRange(location: last, length: 1), in: container)
        let line = manager.lineFragmentRect(forGlyphAt: last, effectiveRange: nil)
        let origin = textContainerOrigin
        let text = suggestion.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
        let shown = suggestion.contains("\n") ? text + " …" : text
        NSAttributedString(string: shown, attributes: [.font: font ?? .monospacedSystemFont(ofSize: 13, weight: .regular),
                                                         .foregroundColor: suggestionColor])
            .draw(at: CGPoint(x: origin.x + glyph.maxX, y: origin.y + line.minY + lineTopInset))
    }

    override func keyDown(with event: NSEvent) {
        // While a command runs the keys are the program's, even if the editor was clicked: Ctrl+C must interrupt it.
        if session?.isNativeInputActive == false, event.modifierFlags.contains(.command) == false, let grid = session?.gridView {
            window?.makeFirstResponder(grid)
            grid.keyDown(with: event)
            return
        }
        // Scrolling the history from the prompt; ⌘↑/⌘↓ only move between commands while the command is one line
        // (in a longer one they go to its first and last line).
        if let action = KeyMapping.scrollAction(for: event) {
            let jumps = action == .previousPrompt || action == .nextPrompt
            if jumps == false || string.contains("\n") == false {
                session?.scroll(action)
                return
            }
        }
        // Caps Lock (and the fn flag arrows carry) must not stop Ctrl+C from being Ctrl+C.
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.capsLock, .function, .numericPad])
        if flags == .control, let key = event.charactersIgnoringModifiers?.lowercased() {
            switch key {
            case "c":
                // As in Warp: Ctrl+C at the prompt drops what was typed (and the list, if open).
                session?.closeMenu()
                show("")
                return
            case "d" where string.isEmpty:
                // End of input: the shell exits, as with Ctrl+D on its own prompt.
                session?.write([0x04])
                return
            case "l":
                session?.clearScreen()
                return
            case "r":
                session?.openHistoryMenu()
                return
            default:
                break
            }
        }
        super.keyDown(with: event)
    }

    /// ⌘C with nothing selected here copies what is selected in the grid.
    @objc override func copy(_ sender: Any?) {
        if selectedRange().length == 0, let text = session?.engine.selectedText, text.isEmpty == false {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            return
        }
        super.copy(sender)
    }

    /// ⌘K reaches the terminal from here too.
    @objc func clearScreen(_ sender: Any?) {
        session?.clearScreen()
    }

    // Plain text only: a paste must never carry styles into the command.
    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] { [.string] }
}
