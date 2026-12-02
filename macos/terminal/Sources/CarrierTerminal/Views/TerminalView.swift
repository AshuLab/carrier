import AppKit
import GhosttyVt
import SwiftUI

/// The grid of one session: draws it, sends it keys, pastes and scrolls.
public final class TerminalView: NSView {
    public let session: TerminalSession
    private var renderer: GridRenderer
    private var blinkTimer: Timer?
    private var cursorOn = true
    private var scrollRemainder: CGFloat = 0

    /// The block under the pointer and where it is drawn, so the host can float its own controls over it.
    /// The pinned command's block is not reported here: its controls belong on the bar (`onPinnedBlock`).
    public var onBlockHover: ((BlockFrame?) -> Void)?
    /// The block held in the pinned command bar and where its controls go, nil when none is (or it is folded):
    /// the host shows the same controls as on a hover there, always, with one that folds it.
    public var onPinnedBlock: ((BlockFrame?) -> Void)?
    /// ⌘-click on a link (an OSC 8 hyperlink or a URL in the text). nil opens http, https and mailto links in the
    /// default app and ignores the rest; a host that sets it decides for every link, so check its scheme.
    public var onOpenLink: ((URL) -> Void)?
    /// The menu for a right click on a block; the host builds it with its own items.
    public var blockMenu: ((CommandBlock) -> NSMenu?)?
    private var hoveredBlock: BlockFrame?
    private var pinnedBlock: BlockFrame?
    /// What `onBlockHover` was last told, which is not always `hoveredBlock`: the pinned block's hover reports nil.
    private var reportedHover: BlockFrame?
    /// The press landed on the pinned command: its drag and release are not the selection's.
    private var pressedPinned = false
    private var pointer: CGPoint?

    public init(session: TerminalSession) {
        self.session = session
        let config = session.configuration
        renderer = GridRenderer(appearance: config.appearance, blocks: config.blocks)
        super.init(frame: .zero)
        session.onOutput = { [weak self] in self?.outputArrived() }
        session.askToCopy = { [weak self] text, unfocused, decide in
            guard let self else { return decide(false) }
            askToCopy(text, unfocused: unfocused, decide: decide)
        }
        session.gridView = self
        session.onAppearance = { [weak self] in self?.appearanceChanged() }
        registerForDraggedTypes([.fileURL])
        scroller.target = self
        scroller.action = #selector(scrollerMoved(_:))
        scroller.isHidden = true
        addSubview(scroller)
        NotificationCenter.default.addObserver(self, selector: #selector(scrollerStyleChanged),
                                               name: NSScroller.preferredScrollerStyleDidChangeNotification, object: nil)
        lastBell = session.signals.bellAt
    }

    // MARK: Scrollbar

    /// The system's scrollbar on the right edge: overlay (shown while the view moves, then faded) or always there, as
    /// System Settings says. Dragging it, or clicking its track, scrolls the history.
    private let scroller = NSScroller()
    private var lastScroll: (total: Int, offset: Int, visible: Int)?
    private var scrollerFade: DispatchWorkItem?

    private func positionScroller() {
        scroller.scrollerStyle = NSScroller.preferredScrollerStyle
        let width = NSScroller.scrollerWidth(for: .regular, scrollerStyle: scroller.scrollerStyle)
        scroller.frame = CGRect(x: bounds.width - width, y: 0, width: width, height: bounds.height)
    }

    @objc private func scrollerStyleChanged() {
        positionScroller()
        lastScroll = nil
        updateScroller()
    }

    private func updateScroller() {
        let position = session.engine.scrollPosition
        let scrollable = position.total > position.visible && session.isAltScreen == false
        guard scrollable else {
            scroller.isHidden = true
            lastScroll = position
            return
        }
        let moved = lastScroll.map { $0 != position } ?? true
        lastScroll = position
        scroller.knobProportion = CGFloat(position.visible) / CGFloat(position.total)
        scroller.doubleValue = Double(position.offset) / Double(position.total - position.visible)
        scroller.isHidden = false
        guard scroller.scrollerStyle == .overlay else { scroller.alphaValue = 1; return }
        guard moved else { return }
        scroller.alphaValue = 1
        scrollerFade?.cancel()
        let fade = DispatchWorkItem { [weak self] in
            NSAnimationContext.runAnimationGroup { $0.duration = 0.3; self?.scroller.animator().alphaValue = 0 }
        }
        scrollerFade = fade
        DispatchQueue.main.asyncAfter(deadline: .now() + FixedStyle.scrollerFadeDelay, execute: fade)
    }

    @objc private func scrollerMoved(_ sender: NSScroller) {
        let position = session.engine.scrollPosition
        let page = max(position.visible - 1, 1)
        switch sender.hitPart {
        case .decrementPage: session.engine.scroll(rows: -page)
        case .incrementPage: session.engine.scroll(rows: page)
        default: session.engine.scroll(toRow: Int((sender.doubleValue * Double(position.total - position.visible)).rounded()))
        }
        needsDisplay = true
    }

    // MARK: Bell

    /// The host's own bell: when set, the pane neither sounds nor flashes (`behavior.bell` is the host's to apply).
    public var onBell: (() -> Void)?
    private var lastBell: Date?
    private var lastRung = Date.distantPast
    private var flashStarted: Date?
    private var flashTimer: Timer?

    private func ringIfBelled() {
        let bell = session.engine.signals.bellAt
        guard bell != lastBell else { return }
        lastBell = bell
        guard bell != nil, Date().timeIntervalSince(lastRung) >= session.configuration.behavior.bellMinInterval else { return }
        lastRung = Date()
        if let onBell { onBell(); return }
        let style = session.configuration.behavior.bell
        if style == .sound || style == .both { NSSound.beep() }
        if style == .visual || style == .both { flash() }
    }

    private func flash() {
        flashStarted = Date()
        flashTimer?.invalidate()
        flashTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self, let started = self.flashStarted else { return timer.invalidate() }
                if Date().timeIntervalSince(started) > self.session.configuration.behavior.bellFlashDuration {
                    self.flashStarted = nil
                    timer.invalidate()
                }
                self.needsDisplay = true
            }
        }
    }

    private func drawFlash(_ ctx: CGContext, color: RGB) {
        guard let started = flashStarted else { return }
        // Reduce Motion: a still flash rather than a fade.
        let fades = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion == false
        let alpha = Self.flashAlpha(session.configuration.behavior, elapsed: Date().timeIntervalSince(started), fades: fades)
        ctx.setFillColor(color.cgColor.copy(alpha: alpha)!)
        ctx.fill(bounds)
    }

    /// The visual bell's strength `elapsed` seconds in: `bellFlashOpacity`, fading to nothing over `bellFlashDuration` (still while it lasts when `fades` is off).
    static func flashAlpha(_ behavior: TerminalConfiguration.Behavior, elapsed: TimeInterval, fades: Bool) -> CGFloat {
        let left = fades ? max(0, 1 - elapsed / behavior.bellFlashDuration) : 1
        return behavior.bellFlashOpacity * left
    }

    // MARK: Drop

    public override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        droppedPaths(sender).isEmpty ? [] : .copy
    }

    /// Files dropped on the pane type their paths, escaped for the shell and separated by spaces: into the native
    /// editor at the prompt, as a paste to whatever runs otherwise (Claude Code takes a dropped image this way).
    public override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let paths = droppedPaths(sender)
        guard paths.isEmpty == false else { return false }
        let text = paths.map(Completer.escaped).joined(separator: " ") + " "
        if session.isNativeInputActive {
            session.inputText += (session.inputText.isEmpty || session.inputText.hasSuffix(" ") ? "" : " ") + text
        } else {
            session.paste(text)
        }
        return true
    }

    private func droppedPaths(_ sender: NSDraggingInfo) -> [String] {
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        return (urls ?? []).map(\.path)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("TerminalView is built in code") }

    deinit { blinkTimer?.invalidate() }

    public override var isFlipped: Bool { true }
    public override var acceptsFirstResponder: Bool { true }
    public override var isOpaque: Bool { session.configuration.appearance.backgroundOpacity >= 1 }

    // MARK: Size

    public override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        positionScroller()
        resizeGrid()
    }

    private func resizeGrid() {
        let config = session.configuration
        let width = bounds.width - 2 * config.appearance.horizontalPadding
        let height = bounds.height - 2 * config.appearance.verticalPadding
        guard width > 0, height > 0 else { return }
        let cols = UInt16(max(1, Int(width / renderer.metrics.width)))
        let rows = UInt16(max(1, Int(height / renderer.metrics.height)))
        session.resize(cols: cols, rows: rows, cellWidth: renderer.metrics.width, cellHeight: renderer.metrics.height)
        needsDisplay = true
    }

    private func appearanceChanged() {
        let config = session.configuration
        renderer = GridRenderer(appearance: config.appearance, blocks: config.blocks)
        resizeGrid()
        // A new interval needs a new timer.
        blinkTimer?.invalidate()
        blinkTimer = nil
        updateBlink()
        needsDisplay = true
    }

    // MARK: Drawing

    public override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        // While the program holds the screen (mode 2026), whatever else redraws (the cursor's blink, a hover) draws
        // the last whole frame, not one half written.
        var snapshot = session.engine.isRenderHeld ? lastSnapshot ?? session.engine.snapshot() : session.engine.snapshot()
        lastSnapshot = snapshot
        snapshot.showsRunning = session.showsRunning
        // Below 1 the host's view behind shows through the pane's own background (its glass); cells keep theirs.
        ctx.clear(bounds)
        ctx.setFillColor(snapshot.background.cgColor.copy(alpha: session.configuration.appearance.backgroundOpacity)!)
        ctx.fill(bounds)
        let config = session.configuration
        layout = makeLayout(snapshot)
        pinned = PaneLayout.pinned(snapshot, layout: layout, configuration: config, renderer: renderer, width: bounds.width,
                                   isAltScreen: session.isAltScreen, isFolded: session.isPinnedCommandFolded)
        renderer.draw(snapshot, in: ctx, originX: config.appearance.horizontalPadding, layout: layout, canvas: bounds.size,
                      blocks: config.blocks, headers: PaneLayout.headers(snapshot, configuration: config),
                      pinned: pinned, paddingTop: config.appearance.verticalPadding,
                      cursorOn: cursorOn, focused: isFocused,
                      hover: hoveredBlock.map { HoverPaint(block: $0.block.id, configuration: config) })
        drawMarkedText(snapshot)
        drawFlash(ctx, color: snapshot.foreground)
        // Output and scrolling move blocks under a still pointer, and the scrollbar with them.
        DispatchQueue.main.async { [weak self] in
            self?.updatePinned(background: snapshot.background, failed: snapshot.blockColors.failed)
            self?.updateHover(snapshot.blocks)
            self?.updateScroller()
        }
    }

    /// The text being composed, over the cells at the cursor, underlined.
    private func drawMarkedText(_ snapshot: GridSnapshot) {
        guard marked.length > 0, let rect = cursorRect(snapshot) else { return }
        let font = session.configuration.appearance.resolvedFont()
        let text = NSAttributedString(string: marked.string, attributes: [
            .font: font, .foregroundColor: NSColor(cgColor: snapshot.foreground.cgColor) ?? .textColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
        ])
        NSColor(cgColor: snapshot.background.cgColor)?.setFill()
        CGRect(x: rect.minX, y: rect.minY, width: text.size().width, height: rect.height).fill()
        text.draw(at: CGPoint(x: rect.minX, y: rect.minY))
    }

    /// The cursor's cell in view points, or nil when it is not drawn.
    private func cursorRect(_ snapshot: GridSnapshot) -> CGRect? {
        guard let cursor = snapshot.cursor, layout.isDrawn(cursor.y) else { return nil }
        return CGRect(x: session.configuration.appearance.horizontalPadding + CGFloat(cursor.x) * renderer.metrics.width,
                      y: layout.tops[cursor.y], width: renderer.metrics.width, height: renderer.metrics.height)
    }

    // MARK: Blocks

    private func makeLayout(_ snapshot: GridSnapshot) -> RowLayout {
        // Only with an editor on screen: hiding the prompt with nothing in its place would leave typing blind.
        let hidden = session.isNativeInputActive && session.inputView != nil ? session.engine.livePromptRow() : nil
        return PaneLayout.make(snapshot, configuration: session.configuration, renderer: renderer,
                               viewHeight: bounds.height, isAltScreen: session.isAltScreen, hiddenFrom: hidden)
    }

    /// The last frame's pinned command, for its clicks.
    private var pinned: PinnedCommand?

    /// Where the last frame put each row; the pointer is read through it.
    private var layout = RowLayout.plain(rows: 0, rowHeight: 1, paddingTop: 0)

    private func frame(of span: BlockSpan) -> BlockFrame? {
        let config = session.configuration
        guard let rect = layout.hoverRect(of: span, width: bounds.width, margin: config.blocks.hover.margin),
              let frame = layout.blocks[span.block.id] else { return nil }
        // The header line (carrier), else the block's first drawn row: where the host puts its controls.
        let width = bounds.width - config.appearance.horizontalPadding
        let header: CGRect
        if let line = frame.headerLine {
            header = CGRect(x: 0, y: line.lowerBound, width: width, height: line.upperBound - line.lowerBound)
        } else if let rows = layout.drawnRows(of: span) {
            header = CGRect(x: 0, y: layout.tops[rows.lowerBound], width: width, height: renderer.metrics.height)
        } else {
            header = CGRect(x: 0, y: frame.contentTop, width: width, height: renderer.metrics.height)
        }
        return BlockFrame(block: span.block, rect: rect, header: header, surface: config.hoverColor)
    }

    private func updatePinned(background: RGB, failed: RGB) {
        var found: BlockFrame?
        if let pinned, let controls = pinned.controls {
            let failedTint = session.configuration.blocks.tintFailures && (pinned.block.exitCode ?? 0) != 0
            found = BlockFrame(block: pinned.block, rect: pinned.rect, header: controls,
                               surface: failedTint ? background.mixed(with: failed, by: session.configuration.blocks.failureTintOpacity) : background)
        }
        guard found != pinnedBlock else { return }
        pinnedBlock = found
        onPinnedBlock?(found)
    }

    private func block(at point: CGPoint, in spans: [BlockSpan]) -> BlockSpan? {
        layout.block(at: point, in: spans)
    }

    /// The pointer on the plain grid, for the selection and for programs that read the mouse.
    private func gridPoint(_ event: NSEvent) -> CGPoint {
        layout.ungapped(convert(event.locationInWindow, from: nil), paddingTop: session.configuration.appearance.verticalPadding)
    }

    private func updateHover(_ spans: [BlockSpan]? = nil) {
        var found: BlockFrame?
        // Over the pinned command the block under it is hidden: no hover there.
        if let pointer, pinned?.rect.contains(pointer) != true {
            found = block(at: pointer, in: spans ?? session.engine.visibleBlocks()).flatMap(frame(of:))
        }
        if found?.block.id != hoveredBlock?.block.id { needsDisplay = true }
        hoveredBlock = found
        // Compared with what was reported, so a pin that folds or unfolds under a still pointer is told too.
        let reported = found?.block.id == pinnedBlock?.block.id ? nil : found
        guard reported != reportedHover else { return }
        reportedHover = reported
        onBlockHover?(reported)
    }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                       owner: self))
    }

    private func link(at event: NSEvent) -> URL? {
        let cell = geometry.cell(at: gridPoint(event))
        return session.engine.link(atColumn: Int(cell.x), row: Int(cell.y))
    }

    /// ⌘ over a link shows the pointing hand, so a click is known to open it. Only the hand is ours to undo:
    /// any other cursor (a host control's) is left alone.
    private func updateLinkCursor(_ event: NSEvent) {
        let overLink = event.modifierFlags.contains(.command) && bounds.contains(convert(event.locationInWindow, from: nil))
            && link(at: event) != nil
        guard overLink != showsLinkCursor else { return }
        showsLinkCursor = overLink
        (overLink ? NSCursor.pointingHand : NSCursor.arrow).set()
    }

    private var showsLinkCursor = false

    public override func flagsChanged(with event: NSEvent) {
        super.flagsChanged(with: event)
        updateLinkCursor(event)
    }

    public override func mouseMoved(with event: NSEvent) {
        updateLinkCursor(event)
        if session.engine.isMouseTracking {
            // Any-event tracking (htop, some TUIs) wants plain motion; the encoder drops it otherwise.
            report(GHOSTTY_MOUSE_ACTION_MOTION, nil, event)
        }
        pointer = convert(event.locationInWindow, from: nil)
        updateHover()
    }

    public override func mouseExited(with event: NSEvent) {
        pointer = nil
        updateHover()
    }

    /// Right click: the host's block menu (`blockMenu`) for the block under the pointer, then what every Mac text view
    /// has: a link's Open and Copy, Copy, Paste, Select All, Clear.
    public override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil)
        let menu = block(at: point, in: session.engine.visibleBlocks()).flatMap { blockMenu?($0.block) } ?? NSMenu()
        if menu.items.isEmpty == false { menu.addItem(.separator()) }
        if let url = link(at: event) {
            menu.addItem(item("Open Link", #selector(openLinkItem(_:)), url))
            menu.addItem(item("Copy Link", #selector(copyLinkItem(_:)), url))
            menu.addItem(.separator())
        }
        menu.addItem(item("Copy", #selector(copy(_:)), enabled: session.engine.hasSelection))
        menu.addItem(item("Paste", #selector(paste(_:)), enabled: NSPasteboard.general.string(forType: .string) != nil))
        menu.addItem(item("Select All", #selector(selectAll(_:))))
        menu.addItem(.separator())
        menu.addItem(item("Clear", #selector(clearScreen(_:)), enabled: session.isAltScreen == false))
        return menu
    }

    private func item(_ title: String, _ action: Selector, _ url: URL? = nil, enabled: Bool = true) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: enabled ? action : nil, keyEquivalent: "")
        item.target = self
        item.representedObject = url
        return item
    }

    @objc private func openLinkItem(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        open(url)
    }

    @objc private func copyLinkItem(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        put(url.absoluteString)
    }

    private var isFocused: Bool { window?.isKeyWindow == true && window?.firstResponder === self }

    // MARK: Focus and blink

    public override func becomeFirstResponder() -> Bool {
        defer { updateBlink(); needsDisplay = true; session.focusMayHaveChanged() }
        return true
    }

    public override func resignFirstResponder() -> Bool {
        defer { updateBlink(); needsDisplay = true; session.focusMayHaveChanged() }
        return true
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        session.focusMayHaveChanged()
        guard let window else { return }
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(windowFocusChanged), name: name, object: window)
        }
    }

    @objc private func windowFocusChanged() {
        updateBlink()
        needsDisplay = true
        session.focusMayHaveChanged()
    }

    // MARK: Synchronized output

    private var holdTimer: Timer?
    private var lastSnapshot: GridSnapshot?

    /// New output is drawn on the next frame, unless the program holds the screen (mode 2026) to draw a frame whole:
    /// then on its release, or after `FixedStyle.renderHoldTimeout`, when the hold is let go of.
    private func outputArrived() {
        ringIfBelled()
        guard session.engine.isRenderHeld else {
            holdTimer?.invalidate()
            holdTimer = nil
            needsDisplay = true
            return
        }
        guard holdTimer == nil else { return }
        holdTimer = Timer.scheduledTimer(withTimeInterval: FixedStyle.renderHoldTimeout, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.holdTimer = nil
                self?.session.engine.releaseRenderHold()
                self?.needsDisplay = true
            }
        }
    }

    /// Blinks only in the focused pane, and never with Reduce Motion.
    private func updateBlink() {
        let wants = session.configuration.appearance.cursorBlink && isFocused
            && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion == false
        cursorOn = true
        guard wants else { blinkTimer?.invalidate(); blinkTimer = nil; return }
        guard blinkTimer == nil else { return }
        blinkTimer = Timer.scheduledTimer(withTimeInterval: session.configuration.appearance.cursorBlinkInterval, repeats: true) { [weak self] _ in
            guard let self else { return }
            cursorOn.toggle()
            needsDisplay = true
        }
    }

    // MARK: Keyboard

    public override func keyDown(with event: NSEvent) {
        // Scrolling the history; a full-screen program gets these keys as its own.
        if session.isAltScreen == false, let action = KeyMapping.scrollAction(for: event) {
            session.scroll(action)
            return
        }
        // ⌘ shortcuts belong to the menus (copy, paste, new pane…).
        if event.modifierFlags.contains(.command) { super.keyDown(with: event); return }
        // At the prompt, typing belongs to the native editor even after a click on the grid.
        if session.isNativeInputActive, let input = session.inputView {
            window?.makeFirstResponder(input)
            input.keyDown(with: event)
            return
        }
        let input = KeyMapping.input(for: event, optionAsAlt: session.engine.optionAsAlt)
        // Text goes through the system's input methods, so dead keys (´ then a), Option compositions and IMEs
        // (Japanese, Chinese) work as in any Mac app. Ctrl chords and an Option set to send Alt are keys, not text.
        if KeyMapping.composesText(event, optionAsAlt: session.engine.optionAsAlt) {
            let wasComposing = marked.length > 0
            composedText = []
            interpretKeyEvents([event])
            let typed = composedText ?? []
            composedText = nil
            if typed.isEmpty == false {
                // What the input method made (á, ñ, 日本): sent as this key's text.
                for text in typed {
                    var composed = input
                    composed.text = text
                    session.sendKey(composed)
                }
            } else if wasComposing == false, marked.length == 0 {
                // No text and nothing composing: a key such as an arrow, Return or Backspace.
                session.sendKey(input)
            }
        } else {
            session.sendKey(input)
        }
        cursorOn = true
        needsDisplay = true
    }

    // MARK: Text input (dead keys, IME)

    /// What the input method is composing, drawn at the cursor until it commits.
    private var marked = NSMutableAttributedString()
    /// Collects what `interpretKeyEvents` commits during one key press; nil outside one.
    private var composedText: [String]?

    /// The editing commands the input method would send (moveLeft:, insertNewline:): the key was already encoded.
    public override func doCommand(by selector: Selector) {}

    public override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // Ctrl+Tab and friends would otherwise go to AppKit's key-view loop.
        guard window?.firstResponder === self, event.modifierFlags.contains(.control),
              event.modifierFlags.contains(.command) == false else { return super.performKeyEquivalent(with: event) }
        keyDown(with: event)
        return true
    }

    /// The host's say on a program copying to the clipboard when it is to be asked (`behavior.clipboardWrite`): the
    /// text, whether the pane is in the background, and the closure to call with true to copy. nil asks with a native
    /// alert on the window.
    public var onConfirmClipboardWrite: ((String, Bool, @escaping (Bool) -> Void) -> Void)?

    private func askToCopy(_ text: String, unfocused: Bool, decide: @escaping (Bool) -> Void) {
        if let onConfirmClipboardWrite { onConfirmClipboardWrite(text, unfocused, decide); return }
        guard let window else { decide(false); return }
        let alert = NSAlert()
        alert.messageText = unfocused
            ? "A program in a pane you are not using wants to copy to the clipboard"
            : "A program wants to copy to the clipboard"
        alert.informativeText = TerminalSession.clipboardPreview(text) + "\n\n\(text.count) characters"
        alert.addButton(withTitle: "Copy")
        alert.addButton(withTitle: "Don't Copy")
        alert.beginSheetModal(for: window) { response in decide(response == .alertFirstButtonReturn) }
    }

    /// The host's say on a paste that would run something (`TerminalSession.pasteNeedsConfirmation`): call the
    /// closure with true to paste. nil asks with a native alert on the window.
    public var onConfirmPaste: ((String, @escaping (Bool) -> Void) -> Void)?

    @objc public func paste(_ sender: Any?) {
        guard let text = NSPasteboard.general.string(forType: .string) else { return }
        guard session.pasteNeedsConfirmation(text) else { session.paste(text); return }
        let decide: (Bool) -> Void = { [weak self] paste in if paste { self?.session.paste(text) } }
        if let onConfirmPaste { onConfirmPaste(text, decide); return }
        guard let window else { return }
        let lines = text.split(whereSeparator: \.isNewline).count
        let alert = NSAlert()
        alert.messageText = "Paste \(lines) lines?"
        alert.informativeText = "Each line break runs what comes before it, as if you pressed Return."
        alert.addButton(withTitle: "Paste")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { response in decide(response == .alertFirstButtonReturn) }
    }

    // MARK: Mouse

    /// The left button went to the program (it asked for the mouse) rather than to our selection.
    private var leftToProgram = false
    private var buttonsDown = 0

    private var geometry: GridGeometry {
        let config = session.configuration
        let size = session.engine.size
        return GridGeometry(viewSize: bounds.size, cellWidth: renderer.metrics.width, cellHeight: renderer.metrics.height,
                            paddingLeft: config.appearance.horizontalPadding, paddingTop: config.appearance.verticalPadding,
                            cols: Int(size.cols), rows: Int(size.rows))
    }

    /// Shift always selects, even when the program reports the mouse, as in every terminal.
    private func programWantsMouse(_ event: NSEvent) -> Bool {
        session.engine.isMouseTracking && event.modifierFlags.contains(.shift) == false
    }

    private func report(_ action: GhosttyMouseAction, _ button: GhosttyMouseButton?, _ event: NSEvent) {
        let point = gridPoint(event)
        let bytes = session.engine.mouseBytes(action, button: button, mods: KeyMapping.mods(event.modifierFlags),
                                              at: point, geometry: geometry, anyButtonPressed: buttonsDown > 0)
        session.write(bytes)
    }

    public override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        // The pinned command: folded, it unfolds; open, it goes back to the block's start (its controls are the host's).
        if let pinned, pinned.rect.contains(convert(event.locationInWindow, from: nil)) {
            if pinned.isFolded {
                session.isPinnedCommandFolded.toggle()
            } else {
                session.engine.scroll(toTopOf: pinned.block)
            }
            pressedPinned = true
            needsDisplay = true
            return
        }
        pressedPinned = false
        // ⌘-click on a link opens it, even over a program that reads the mouse, as in Ghostty.
        if event.modifierFlags.contains(.command), let url = link(at: event) {
            open(url)
            pressedPinned = true  // its drag and release are not the selection's either
            return
        }
        buttonsDown += 1
        leftToProgram = programWantsMouse(event)
        if leftToProgram { report(GHOSTTY_MOUSE_ACTION_PRESS, GHOSTTY_MOUSE_BUTTON_LEFT, event); return }
        session.engine.selectionPress(at: gridPoint(event), geometry: geometry,
                                      time: event.timestamp, repeatInterval: NSEvent.doubleClickInterval)
        needsDisplay = true
    }

    public override func mouseDragged(with event: NSEvent) {
        guard pressedPinned == false else { return }
        if leftToProgram { report(GHOSTTY_MOUSE_ACTION_MOTION, GHOSTTY_MOUSE_BUTTON_LEFT, event); return }
        session.engine.selectionDrag(to: gridPoint(event), geometry: geometry)
        dragPoint = convert(event.locationInWindow, from: nil)
        updateAutoscroll()
        needsDisplay = true
    }

    // MARK: Autoscroll

    private var autoscrollTimer: Timer?
    /// Where the pointer is while a selection is dragged, in view points.
    private var dragPoint: CGPoint?

    /// Dragged past the top or bottom edge, the history scrolls under the selection, faster the farther out.
    private func updateAutoscroll() {
        let outside = dragPoint.map { $0.y < 0 || $0.y > bounds.height } ?? false
        guard outside, session.isAltScreen == false else {
            autoscrollTimer?.invalidate()
            autoscrollTimer = nil
            return
        }
        guard autoscrollTimer == nil else { return }
        autoscrollTimer = Timer.scheduledTimer(withTimeInterval: FixedStyle.autoscrollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.autoscroll() }
        }
    }

    private func autoscroll() {
        guard let point = dragPoint else { return updateAutoscroll() }
        let distance = point.y < 0 ? -point.y : point.y - bounds.height
        let rows = min(1 + Int(distance / renderer.metrics.height), FixedStyle.autoscrollMaxRows)
        session.engine.scroll(rows: point.y < 0 ? -rows : rows)
        // The selection follows to the row now at that edge.
        let edge = CGPoint(x: point.x, y: min(max(point.y, 1), bounds.height - 1))
        let inGrid = layout.ungapped(edge, paddingTop: session.configuration.appearance.verticalPadding)
        session.engine.selectionDrag(to: inGrid, geometry: geometry)
        needsDisplay = true
    }

    private func stopAutoscroll() {
        dragPoint = nil
        updateAutoscroll()
    }

    public override func mouseUp(with event: NSEvent) {
        stopAutoscroll()
        guard pressedPinned == false else {
            pressedPinned = false
            return
        }
        buttonsDown = max(0, buttonsDown - 1)
        if leftToProgram { report(GHOSTTY_MOUSE_ACTION_RELEASE, GHOSTTY_MOUSE_BUTTON_LEFT, event); return }
        session.engine.selectionRelease(at: gridPoint(event), geometry: geometry)
        if session.configuration.behavior.copyOnSelect, let text = session.engine.selectedText, text.isEmpty == false { put(text) }
        needsDisplay = true
    }

    public override func rightMouseDown(with event: NSEvent) {
        guard programWantsMouse(event) else { super.rightMouseDown(with: event); return }
        buttonsDown += 1
        report(GHOSTTY_MOUSE_ACTION_PRESS, GHOSTTY_MOUSE_BUTTON_RIGHT, event)
    }

    public override func rightMouseUp(with event: NSEvent) {
        guard programWantsMouse(event) else { super.rightMouseUp(with: event); return }
        buttonsDown = max(0, buttonsDown - 1)
        report(GHOSTTY_MOUSE_ACTION_RELEASE, GHOSTTY_MOUSE_BUTTON_RIGHT, event)
    }

    public override func otherMouseDown(with event: NSEvent) {
        guard programWantsMouse(event) else { return }
        buttonsDown += 1
        report(GHOSTTY_MOUSE_ACTION_PRESS, GHOSTTY_MOUSE_BUTTON_MIDDLE, event)
    }

    public override func otherMouseUp(with event: NSEvent) {
        guard programWantsMouse(event) else { return }
        buttonsDown = max(0, buttonsDown - 1)
        report(GHOSTTY_MOUSE_ACTION_RELEASE, GHOSTTY_MOUSE_BUTTON_MIDDLE, event)
    }

    public override func scrollWheel(with event: NSEvent) {
        // Trackpads send points, wheels send lines.
        let lines = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY / renderer.metrics.height : event.scrollingDeltaY
        scrollRemainder += lines
        let whole = Int(scrollRemainder)
        guard whole != 0 else { return }
        scrollRemainder -= CGFloat(whole)

        switch session.engine.wheelRoute {
        case .scrollback:
            session.engine.scroll(rows: -whole)
        case .program:
            // Buttons 4 and 5 are the wheel's up and down.
            let button = whole > 0 ? GHOSTTY_MOUSE_BUTTON_FOUR : GHOSTTY_MOUSE_BUTTON_FIVE
            for _ in 0..<abs(whole) { report(GHOSTTY_MOUSE_ACTION_PRESS, button, event) }
        case .arrows:
            let key = whole > 0 ? GHOSTTY_KEY_ARROW_UP : GHOSTTY_KEY_ARROW_DOWN
            for _ in 0..<abs(whole) { session.sendKey(TerminalEngine.KeyInput(key: key, mods: 0, text: "", unshifted: 0)) }
        }
        needsDisplay = true
    }

    /// A link from the grid: the host's `onOpenLink`, else the default app for the few schemes that are safe to open.
    private func open(_ url: URL) {
        if let onOpenLink {
            onOpenLink(url)
        } else if let scheme = url.scheme?.lowercased(), TerminalEngine.openableSchemes.contains(scheme) {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Copy

    @objc public func copy(_ sender: Any?) {
        guard let text = session.engine.selectedText, text.isEmpty == false else { NSSound.beep(); return }
        put(text)
    }

    /// The host binds it to ⌘K (or whatever its menu says).
    @objc public func clearScreen(_ sender: Any?) {
        session.clearScreen()
    }

    @objc public override func selectAll(_ sender: Any?) {
        session.engine.selectAll()
        needsDisplay = true
    }

    private func put(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

extension TerminalView: NSTextInputClient {
    public func insertText(_ string: Any, replacementRange: NSRange) {
        let text = (string as? NSAttributedString)?.string ?? (string as? String) ?? ""
        marked = NSMutableAttributedString()
        guard text.isEmpty == false else { return needsDisplay = true }
        if composedText != nil {
            composedText?.append(text)
        } else {
            // From outside a key press: the emoji picker, dictation.
            session.paste(text)
        }
        needsDisplay = true
    }

    public func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        marked = NSMutableAttributedString(string: (string as? NSAttributedString)?.string ?? (string as? String) ?? "")
        needsDisplay = true
    }

    public func unmarkText() {
        marked = NSMutableAttributedString()
        needsDisplay = true
    }

    public func selectedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
    public func markedRange() -> NSRange { marked.length > 0 ? NSRange(location: 0, length: marked.length) : NSRange(location: NSNotFound, length: 0) }
    public func hasMarkedText() -> Bool { marked.length > 0 }
    public func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? { nil }
    public func validAttributesForMarkedText() -> [NSAttributedString.Key] { [] }
    public func characterIndex(for point: NSPoint) -> Int { NSNotFound }

    /// Where the input method puts its candidate window: under the cursor, in screen coordinates.
    public func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        let rect = cursorRect(session.engine.snapshot()) ?? CGRect(x: 0, y: 0, width: 1, height: renderer.metrics.height)
        guard let window else { return .zero }
        return window.convertToScreen(convert(rect, to: nil))
    }
}

/// A block and the rectangle it covers in the view (top-left origin), clipped to what is visible.
public struct BlockFrame: Equatable {
    public let block: CommandBlock
    public let rect: CGRect
    /// The block's top row, inside the right padding: where the host puts its controls.
    public let header: CGRect
    /// What is painted under the controls (the hover, or the pinned bar), so controls drawn on it match.
    public let surface: RGB
}

/// A session's grid in SwiftUI.
public struct TerminalPane: NSViewRepresentable {
    public let session: TerminalSession
    public var onBlockHover: ((BlockFrame?) -> Void)?
    public var onPinnedBlock: ((BlockFrame?) -> Void)?
    public var blockMenu: ((CommandBlock) -> NSMenu?)?
    public var onOpenLink: ((URL) -> Void)?
    /// A paste that would run something; see `TerminalView.onConfirmPaste`.
    public var onConfirmPaste: ((String, @escaping (Bool) -> Void) -> Void)?
    /// A program copying to the clipboard; see `TerminalView.onConfirmClipboardWrite`.
    public var onConfirmClipboardWrite: ((String, Bool, @escaping (Bool) -> Void) -> Void)?
    /// The host's own bell; see `TerminalView.onBell`.
    public var onBell: (() -> Void)?

    public init(session: TerminalSession, onBlockHover: ((BlockFrame?) -> Void)? = nil,
                onPinnedBlock: ((BlockFrame?) -> Void)? = nil, blockMenu: ((CommandBlock) -> NSMenu?)? = nil,
                onOpenLink: ((URL) -> Void)? = nil, onConfirmPaste: ((String, @escaping (Bool) -> Void) -> Void)? = nil,
                onConfirmClipboardWrite: ((String, Bool, @escaping (Bool) -> Void) -> Void)? = nil,
                onBell: (() -> Void)? = nil) {
        self.session = session
        self.onBell = onBell
        self.onConfirmPaste = onConfirmPaste
        self.onConfirmClipboardWrite = onConfirmClipboardWrite
        self.onBlockHover = onBlockHover
        self.onPinnedBlock = onPinnedBlock
        self.blockMenu = blockMenu
        self.onOpenLink = onOpenLink
    }

    public func makeNSView(context: Context) -> TerminalView {
        let view = TerminalView(session: session)
        updateNSView(view, context: context)
        if session.isStarted == false {
            do { try session.start() } catch { NSLog("CarrierTerminal: could not start the shell: \(error)") }
        }
        return view
    }

    public func updateNSView(_ view: TerminalView, context: Context) {
        view.onBlockHover = onBlockHover
        view.onPinnedBlock = onPinnedBlock
        view.onOpenLink = onOpenLink
        view.onConfirmPaste = onConfirmPaste
        view.onConfirmClipboardWrite = onConfirmClipboardWrite
        view.onBell = onBell
        view.blockMenu = blockMenu
    }
}
