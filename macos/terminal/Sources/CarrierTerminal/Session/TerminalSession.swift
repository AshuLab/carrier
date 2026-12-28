import AppKit
import CPty
import Darwin
import Foundation
import Observation

/// A shell on a pseudo-terminal, read into a `TerminalEngine`.
/// This is the contract with the host app: everything a sidebar, a tab or a close button needs is a property here.
/// Main thread only: its pty and exit sources fire on the main queue.
@MainActor
@Observable
public final class TerminalSession {
    public let id = UUID()
    public private(set) var title = ""
    public private(set) var workingDirectory: String?
    public private(set) var phase: CommandPhase = .unknown
    public private(set) var blocks: [CommandBlock] = []
    public private(set) var isAltScreen = false
    /// The name of the process in the foreground of the pty: the shell itself, or what it is running.
    public private(set) var foregroundProcess: String?
    /// Something other than the shell owns the terminal (the signal for "confirm before closing").
    public private(set) var hasForegroundJob = false
    /// nil while the shell lives.
    public private(set) var exitStatus: Int32?
    /// Bells, desktop notifications, progress and program status reports, for a host's "needs you" or "done".
    /// Whether one should mark the pane (it is not focused, say) is the host's call.
    public private(set) var signals = ProgramSignals()
    /// The shell's terminal device (`/dev/ttys007`), for a host that reads which processes run on it. nil until started.
    public private(set) var ttyName: String?

    /// The input panel belongs on screen: input at the bottom, a shell that reports its prompt, no full-screen program.
    public private(set) var showsInputPanel = false
    /// The shell waits at its prompt: what is typed goes to the native editor, not to the grid.
    public private(set) var isNativeInputActive = false
    /// What is in the native editor.
    public var inputText = "" {
        didSet { inputChanged() }
    }
    /// The list above the editor while it is open: Ctrl+R's history or Tab's completions.
    public private(set) var inputMenu: InputMenu?
    /// The rest of the newest command that starts with what is typed, for the editor to show dimmed after the cursor.
    /// nil while nothing matches, a list is open or `input.autosuggestions` is off.
    public private(set) var suggestion: String?
    /// A command has been running long enough to show it (`blocks.runningRevealDelay`): the grid draws its
    /// running bar and cursor row, and a host shows its running state (a Stop button, a dimmed editor) only now.
    /// A command that ends sooner never sets it, so a quick `cd` does not flicker.
    public private(set) var showsRunning = false
    /// This pane's pinned command is folded into a small tab (its chevron, or a host shortcut). Not saved: per pane,
    /// per session, as Warp's "toggle in active pane"; `configuration.blocks.pinCommand` turns the feature off.
    public var isPinnedCommandFolded = false {
        didSet { if isPinnedCommandFolded != oldValue { onOutput() } }
    }
    /// What the context chips show (node, git…), read in the background; `configuration.input.chips` picks which.
    public private(set) var context = PromptContext()
    /// The find bar is open (⌘F); closing it ends the search. The host's shortcut sets it, `FindBar` shows it.
    public var isFindOpen = false {
        didSet { if isFindOpen == false, oldValue { endSearch() } }
    }
    /// The search: its query, how many matches and which is selected. nil while there is none.
    public private(set) var searchState: SearchState?
    /// A program is reading a password: the terminal stopped echoing what is typed but still reads whole lines
    /// (`sudo`, `ssh`). A line editor (zsh's own, vim) turns the echo off too, but reads key by key.
    public private(set) var isReadingPassword = false
    /// macOS keeps other apps from reading what is typed in this pane right now (`behavior.secureKeyboardEntry`),
    /// for a host to show a lock.
    public private(set) var isSecureKeyboardEntryOn = false

    /// Every setting of this pane. Assigning it applies everything live except `shell`: that one is fixed when the
    /// session is created (it is what runs), so a value shared by many panes can carry any `shell`.
    /// The value is validated on the way in: numbers out of range are clamped.
    public var configuration: TerminalConfiguration {
        didSet {
            var valid = configuration.validated()
            valid.shell = shell
            if valid != configuration { configuration = valid }
            guard configuration != oldValue else { return }
            engine.apply(configuration)
            updateInputState()
            updateSecureInput()
            if configuration.input.chips != oldValue.input.chips { refreshContext() }
            if configuration.style != oldValue.style { writeStyle() }
            if configuration.input.historySize != oldValue.input.historySize
                || configuration.input.historyFileMaxBytes != oldValue.input.historyFileMaxBytes { resizeHistory() }
            if configuration.input.autosuggestions != oldValue.input.autosuggestions { updateSuggestion() }
            onAppearance()
        }
    }

    @ObservationIgnored public let engine: TerminalEngine
    /// The view redraws on this; set by `TerminalView`.
    @ObservationIgnored var onOutput: () -> Void = {}
    @ObservationIgnored var onAppearance: () -> Void = {}

    /// The shell this session runs, fixed at creation.
    @ObservationIgnored public let shell: TerminalConfiguration.Shell
    @ObservationIgnored private(set) var pid: pid_t = 0
    @ObservationIgnored private(set) var fd: Int32 = -1
    @ObservationIgnored private var readSource: DispatchSourceRead?
    @ObservationIgnored private var writeSource: DispatchSourceWrite?
    @ObservationIgnored private var exitSource: DispatchSourceProcess?
    /// Every dispatch source on `fd` enters it; the fd closes once all of them are cancelled, as GCD requires.
    @ObservationIgnored private var fdUsers = DispatchGroup()
    @ObservationIgnored private var pending: [UInt8] = []
    /// How much of `pending` is written: dropping it a write at a time would move a big paste's every byte each time.
    @ObservationIgnored private var pendingOffset = 0
    @ObservationIgnored private var gridSize: (cols: UInt16, rows: UInt16) = (80, 24)
    /// Set by `clearScreen` while the shell redraws: its clear can push the old screen into the history.
    @ObservationIgnored private var clearHistoryAfterRedraw = false
    /// `engine.inputStarts` when Ctrl+L went out: the redraw is done once it changes. nil once waiting is over.
    @ObservationIgnored private var redrawFrom: Int?
    /// ⌘K arrived while the pty was halfway through a sequence; it runs once a read lands on ground.
    @ObservationIgnored private var clearRequested = false
    /// Our shell hooks were installed, so prompts will be reported: the panel shows from the start instead of popping in.
    @ObservationIgnored private var expectsPrompts = false
    /// The shell our hooks were installed for, nil without them: how its history file is written.
    @ObservationIgnored private var shellKind: ShellKind?
    @ObservationIgnored private let contextProbe = ContextProbe()
    @ObservationIgnored private var runningReveal: DispatchWorkItem?
    @ObservationIgnored var history: CommandHistory
    /// The history file read so far; another one is read when the shell reports a new `HISTFILE`.
    @ObservationIgnored private var historyFile: String?
    /// The last block whose command went into the history.
    @ObservationIgnored private var recordedBlock: Int?
    /// ↑/↓ in progress: the entry shown, and what was typed before, which is also the prefix entries must start with.
    @ObservationIgnored private var browsing: (index: Int, draft: String)?
    /// The session itself is changing `inputText` (history), not the person typing.
    @ObservationIgnored private var isSettingInput = false
    /// Where this session tells its shell the style; nil without the hooks.
    @ObservationIgnored private var styleFile: URL?
    /// What the last context read was asked with; a read runs only when this changes.
    @ObservationIgnored private var contextInput: ContextInput?
    /// Set when the keys were asked for before the view was in a window.
    @ObservationIgnored private var focusPending = false
    /// The grid and the native editor of this session, for moving focus between them as the phase changes.
    @ObservationIgnored weak var gridView: NSView?
    @ObservationIgnored weak var inputView: NSView?

    /// The pane is configured but its shell is not running until `start()` (TerminalPane starts it when shown).
    public init(configuration: TerminalConfiguration = TerminalConfiguration()) throws {
        shell = configuration.shell
        let valid = configuration.validated()
        self.configuration = valid
        history = CommandHistory(limit: valid.input.historySize)
        engine = try TerminalEngine(cols: 80, rows: 24)
        engine.apply(self.configuration)
        // Weak: a host may keep `engine` after the session is gone.
        engine.writeToPty = { [weak self] bytes in self?.write(Array(bytes)) }
        engine.onEvent = { [weak self] in self?.syncFromEngine() }
        engine.onClipboardWrite = { [weak self] text in self?.programWantsToCopy(text) ?? false }
    }

    // Sessions are dropped on the main thread, where their sources run; assumeIsolated stops loudly if one is not.
    deinit { MainActor.assumeIsolated { hangUp() } }

    /// Ends the shell as closing a terminal window does: SIGHUP, the pty closed, the exit collected in the background.
    /// The session stays readable (blocks, title) but runs nothing more. Dropping the session does the same.
    public func hangUp() {
        // Never left on by a pane that is gone: it is the whole app's.
        SecureInput.set(false, for: self)
        if isSecureKeyboardEntryOn { isSecureKeyboardEntryOn = false }
        if let styleFile { try? FileManager.default.removeItem(at: styleFile) }
        let child = pid
        let running = exitStatus == nil && child > 0
        stopIO()
        exitSource?.cancel()
        exitSource = nil
        guard running else { return }
        kill(child, SIGHUP)
        ChildReaper.shared.reap(child)
        // Its exit is collected in the background and not reported here, so the session says how it ended now:
        // as a shell reports a SIGHUP death. A second hang-up (deinit after the host's) then signals nothing.
        exitStatus = 128 + SIGHUP
        hasForegroundJob = false
        foregroundProcess = nil
        updateInputState()
    }

    public var isStarted: Bool { pid > 0 }
    /// The shell's process id, nil until started. A host must not signal it after `exitStatus` is set: it may belong to
    /// another process by then.
    public var shellProcessID: pid_t? { pid > 0 ? pid : nil }

    /// `name` matches one of `patterns`: equal to it, or starting with a pattern's text before its trailing `*`.
    nonisolated static func isUnset(_ name: String, by patterns: [String]) -> Bool {
        patterns.contains { $0.hasSuffix("*") ? name.hasPrefix($0.dropLast()) : name == $0 }
    }

    public func start() throws {
        guard pid == 0 else { return }
        let settings = shell
        let app = ProcessInfo.processInfo.environment
        let program = settings.path ?? app["SHELL"] ?? "/bin/zsh"
        var env = app
        env["TERM"] = "xterm-256color"
        env["COLORTERM"] = "truecolor"
        env["TERM_PROGRAM"] = "CarrierTerminal"
        if env["LANG"] == nil { env["LANG"] = "en_US.UTF-8" }
        env = env.filter { Self.isUnset($0.key, by: settings.unsetEnvironment) == false }
        // The host's variables win over ours.
        env.merge(settings.environment) { _, host in host }
        let name = (program as NSString).lastPathComponent
        // With no arguments, a leading dash makes it a login shell, as Terminal.app and Ghostty start it.
        var argv = settings.arguments.map { [name] + $0 } ?? ["-" + name]
        // Only the person's own shell (no arguments) gets the hooks: one started with the host's (a command pane,
        // `-lc "claude"`) is a classic terminal, and what it runs inherits neither the token nor our folders.
        let kind = settings.arguments == nil ? ShellKind(program: name) : nil
        if let kind, let directory = settings.integrationDirectory {
            // A fresh secret per session: only reports carrying it update the context.
            let token = ShellContext.makeToken()
            engine.contextToken = token
            let folder = URL(fileURLWithPath: directory, isDirectory: true)
            let style = folder.appendingPathComponent("\(kind.rawValue)/\(ShellIntegration.styleFilePrefix)\(getpid())-\(id.uuidString)")
            env = try ShellIntegration.install(kind, in: folder, environment: env, token: token, styleFile: style)
            if kind == .bash { argv = [name] + ShellIntegration.bashArguments(in: folder) }
            shellKind = kind
            styleFile = style
            writeStyle()
            expectsPrompts = true
            updateInputState()
        }
        let envp = env.map { "\($0.key)=\($0.value)" }
        let folder = settings.workingDirectory ?? env["HOME"]
        let child = withCStrings(argv) { argvPtr in
            withCStrings(envp) { envPtr in
                cpty_spawn(program, argvPtr, envPtr, folder, gridSize.cols, gridSize.rows, &fd)
            }
        }
        guard child > 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        pid = child
        var device = [CChar](repeating: 0, count: 128)
        ttyName = ptsname_r(fd, &device, device.count) == 0 ? String(cString: device) : nil
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)

        let master = fd
        let reader = DispatchSource.makeReadSource(fileDescriptor: master, queue: .main)
        fdUsers.enter()
        reader.setEventHandler { [weak self] in self?.readAvailable() }
        reader.setCancelHandler { [fdUsers] in fdUsers.leave() }
        fdUsers.notify(queue: .main) { close(master) }
        reader.resume()
        readSource = reader

        // The shell's exit, not the pty's EOF: a background job can keep the tty open long after the shell is gone.
        let exit = DispatchSource.makeProcessSource(identifier: child, eventMask: .exit, queue: .main)
        exit.setEventHandler { [weak self] in self?.childExited() }
        exit.resume()
        exitSource = exit
    }

    // MARK: Writing

    public func write(_ bytes: [UInt8]) {
        guard fd >= 0, bytes.isEmpty == false else { return }
        pending += bytes
        flush()
    }

    public func send(_ text: String) { write(Array(text.utf8)) }

    public func paste(_ text: String) {
        write(engine.pasteBytes(text))
        engine.scrollToBottom()
        onOutput()
    }

    /// ⌘V with no text on the clipboard: an empty bracketed paste, only to a program that asked for bracketed paste
    /// (mode 2004). Claude Code reads an image from the clipboard on it; anything else sees nothing.
    public func pasteWithoutText() {
        guard engine.mode(2004) else { return }
        send("\u{1B}[200~\u{1B}[201~")
        engine.scrollToBottom()
        onOutput()
    }

    public func interrupt() { write([0x03]) }

    /// Draws the pane again: after a host changed what it shows through `engine` (scrolled, selected), which does not
    /// redraw by itself.
    public func redraw() { onOutput() }

    // MARK: Search

    /// Opens or updates the search; an empty query ends it. The grid highlights every match in view, and the newest
    /// match is selected once found (as in Safari: as you type). The scrollback is read a step at a time.
    public func search(_ query: String) {
        let isNew = query != searchState?.query
        engine.search(query)
        if isNew { selectsFirstMatch = true }
        searchChanged()
        continueSearch()
    }

    /// The search selects its first match once it has one.
    @ObservationIgnored private var selectsFirstMatch = false
    @ObservationIgnored private var searchStepScheduled = false

    /// One step (`FixedStyle.searchStep` of work), then the next on a later turn, until the scrollback is read: the
    /// window keeps drawing and typing in between.
    private func continueSearch() {
        guard searchStepScheduled == false else { return }
        searchStepScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            searchStepScheduled = false
            let more = engine.stepSearch(for: FixedStyle.searchStep)
            if selectsFirstMatch, let state = engine.searchState, state.total > 0 {
                selectsFirstMatch = false
                if state.selected == nil { engine.selectNextMatch() }
            }
            searchChanged()
            if more { continueSearch() }
        }
    }

    /// Enter in a find bar: the next older match, scrolled into view.
    public func selectNextMatch() {
        engine.selectNextMatch()
        searchChanged()
    }

    /// ⇧Enter: the next newer match.
    public func selectPreviousMatch() {
        engine.selectPreviousMatch()
        searchChanged()
    }

    public func endSearch() {
        engine.endSearch()
        selectsFirstMatch = false
        searchChanged()
    }

    // MARK: Clipboard

    /// Puts text on the clipboard; tests swap it so the person's clipboard is left alone.
    @ObservationIgnored var writeClipboard: (String) -> Bool = { text in
        NSPasteboard.general.clearContents()
        return NSPasteboard.general.setString(text, forType: .string)
    }

    /// Asks the person whether a program may copy `text` (`unfocused`: from a pane they are not using) and answers
    /// through the closure. Set by the view: the host's `onConfirmClipboardWrite`, else a native alert. nil (no view
    /// on screen) is a no.
    @ObservationIgnored var askToCopy: ((String, _ unfocused: Bool, @escaping (Bool) -> Void) -> Void)?
    @ObservationIgnored private var isAskingToCopy = false

    /// OSC 52 from the program. `allow` copies at once in the pane with the keys; a pane in the background, and
    /// `ask`, ask first; `deny` never copies. While a question is open, more requests are dropped: a program cannot
    /// pile them up.
    func programWantsToCopy(_ text: String) -> Bool {
        let policy = configuration.behavior.clipboardWrite
        if policy == .deny { return false }
        if policy == .allow, hasFocus { return writeClipboard(text) }
        guard isAskingToCopy == false, let askToCopy else { return false }
        isAskingToCopy = true
        askToCopy(text, hasFocus == false) { [weak self] copy in
            guard let self else { return }
            isAskingToCopy = false
            if copy { _ = writeClipboard(text) }
        }
        return true
    }

    /// What the question shows of the text: control characters out, at most a few lines and characters.
    public nonisolated static func clipboardPreview(_ text: String) -> String {
        let clean = String(String.UnicodeScalarView(text.unicodeScalars.filter { $0 == "\n" || $0 == "\t" || $0.value >= 0x20 && $0.value != 0x7F && ($0.value < 0x80 || $0.value > 0x9F) }))
        var lines = clean.split(separator: "\n", omittingEmptySubsequences: false).prefix(FixedStyle.clipboardPreviewLines).joined(separator: "\n")
        var cut = lines.count < clean.count
        if lines.count > FixedStyle.clipboardPreviewLength {
            lines = String(lines.prefix(FixedStyle.clipboardPreviewLength))
            cut = true
        }
        return cut ? lines + "…" : lines
    }

    // MARK: Scrolling

    /// The keyboard's scrolling: a page, the top or bottom of the history, the previous or next command's prompt.
    public func scroll(_ action: ScrollAction) {
        guard engine.isAltScreen == false else { return }
        let page = max(Int(engine.size.rows) - 1, 1)
        switch action {
        case .pageUp: engine.scroll(rows: -page)
        case .pageDown: engine.scroll(rows: page)
        case .top: engine.scrollToTop()
        case .bottom: engine.scrollToBottom()
        case .previousPrompt: engine.jumpToPrompt(-1)
        case .nextPrompt: engine.jumpToPrompt(1)
        }
        onOutput()
    }

    // MARK: Paste

    /// Pasting `text` as it is would run something: it has a line break and the program did not ask for bracketed
    /// paste, so the shell takes each one as Return. Asked only when `behavior.confirmUnsafePaste`.
    public func pasteNeedsConfirmation(_ text: String) -> Bool {
        configuration.behavior.confirmUnsafePaste && engine.mode(2004) == false
            && text.contains(where: { $0 == "\n" || $0 == "\r" || $0 == "\r\n" })
    }

    private func searchChanged() {
        if searchState != engine.searchState { searchState = engine.searchState }
        onOutput()
    }

    // MARK: Focus

    /// The pane has the keys (its grid or its editor, in the key window). A program that asked (mode 1004) is told
    /// when that changes. Called by the views; checked a turn later, so moving the keys between the grid and the
    /// editor is not a loss and a gain.
    public internal(set) var hasFocus = false

    func focusMayHaveChanged() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let window = gridView?.window ?? inputView?.window
            if focusPending, window != nil { focus() }
            let responder = window?.firstResponder
            let focused = window?.isKeyWindow == true && (responder === gridView || responder === inputView) && responder != nil
            guard focused != hasFocus else { return }
            hasFocus = focused
            write(engine.focusBytes(focused: focused))
            updateSecureInput()
        }
    }

    /// Secure Keyboard Entry while this pane has the keys and the setting asks for it now.
    private func updateSecureInput() {
        let wants = switch configuration.behavior.secureKeyboardEntry {
        case .off: false
        case .passwords: isReadingPassword
        case .always: true
        }
        let on = wants && hasFocus && exitStatus == nil
        SecureInput.set(on, for: self)
        if isSecureKeyboardEntryOn != on { isSecureKeyboardEntryOn = on }
    }

    /// Runs what is in the native editor and empties it. Only while `isNativeInputActive`.
    public func submit() {
        guard isNativeInputActive else { return }
        let command = inputText.trimmingCharacters(in: .newlines)
        guard command.trimmingCharacters(in: .whitespaces).isEmpty == false else { return }
        inputText = ""
        enter(command)
    }

    /// The shell waits for a command: its own prompt is up and nothing else owns the terminal.
    public var isAtPrompt: Bool { (phase == .input || phase == .prompt) && hasForegroundJob == false && exitStatus == nil }

    /// Types the block's command again and runs it, replacing whatever is on the prompt. Only at the prompt.
    /// Only a block the shell reported: any output can print one, with any command in it.
    public func rerun(_ block: CommandBlock) {
        guard isAtPrompt, block.isReportedByShell else { return }
        enter(block.command)
    }

    /// Ctrl+U (the shell's line emptied), the command as a paste, Return. A multi-line command stays one command:
    /// as a bracketed paste where the shell turned it on (zsh, bash 5.1), else each newline typed after Ctrl+V, which
    /// line editors take as a newline in the line and not as Return (macOS's bash 3.2). Control bytes are stripped.
    private func enter(_ command: String) {
        guard command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false else { return }
        engine.scrollToBottom()
        onOutput()
        // A pasted Windows line end would be a Return in the middle (bash 3.2 runs the first line at once).
        let command = command.replacingOccurrences(of: "\r\n", with: "\n")
        whenLineEditorReads(until: Date().addingTimeInterval(FixedStyle.lineEditorWait)) { [weak self] in
            guard let self else { return }
            // fish reads a bracketed paste even before it turns the mode on, and takes Ctrl+V as its own paste.
            let text = engine.mode(2004) || shellKind == .fish
                ? engine.pasteBytes(command, bracketed: true)
                : Array(command.split(separator: "\n", omittingEmptySubsequences: false)
                    .map { self.engine.pasteBytes(String($0)) }
                    .joined(separator: [0x16, 0x0A]))
            write([0x15] + text + [0x0D])
        }
    }

    /// Runs `send` once the shell's line editor reads keys: its prompt is drawn (B). The native editor is ready from
    /// the prompt's start (A), and fish drops what comes before it draws its prompt (it is reading the terminal's
    /// answers then). At most until `deadline`.
    private func whenLineEditorReads(until deadline: Date, _ send: @escaping () -> Void) {
        guard fd >= 0, engine.phase == .prompt, Date() < deadline else { send(); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + FixedStyle.lineEditorPoll) { [weak self] in
            self?.whenLineEditorReads(until: deadline, send)
        }
    }

    /// ⌘K: screen and scrollback gone, prompt on top. Nothing while a full-screen program owns the screen.
    public func clearScreen() {
        guard engine.isAltScreen == false else { return }
        guard engine.isAtGround else {
            // The pty is halfway through a sequence; the next read that lands on ground runs it.
            clearRequested = true
            return
        }
        engine.scrollToBottom()
        if hasForegroundJob {
            engine.clear(screen: true)
            engine.pruneAnchors()
        } else {
            // The shell redraws its prompt (and what was typed) on Ctrl+L; the history goes once it has: at its B mark
            // (fish 4 first pushes the screen into the history), or after a moment for a shell that marks nothing.
            engine.clear(screen: false)
            clearHistoryAfterRedraw = true
            redrawFrom = engine.inputStarts
            DispatchQueue.main.asyncAfter(deadline: .now() + FixedStyle.redrawWait) { [weak self] in
                guard let self, clearHistoryAfterRedraw, fd >= 0 else { return }
                redrawFrom = nil
                readAvailable()
            }
            write([0x0C])
        }
        onOutput()
    }

    /// What the person typed, as the terminal's key encoder renders it.
    func sendKey(_ input: TerminalEngine.KeyInput) {
        let bytes = engine.encode(input)
        guard bytes.isEmpty == false else { return }
        engine.scrollToBottom()
        write(bytes)
    }

    private func flush() {
        while pendingOffset < pending.count {
            let written = pending.withUnsafeBytes { Darwin.write(fd, $0.baseAddress! + pendingOffset, $0.count - pendingOffset) }
            if written > 0 { pendingOffset += written; continue }
            if written < 0, errno == EAGAIN || errno == EINTR {
                // Compacted only while waiting, so the bytes kept are the ones still to write.
                pending.removeFirst(pendingOffset)
                pendingOffset = 0
                waitUntilWritable()
                return
            }
            break
        }
        pending.removeAll()
        pendingOffset = 0
        writeSource?.cancel()
        writeSource = nil
    }

    private func waitUntilWritable() {
        guard writeSource == nil, fd >= 0 else { return }
        let source = DispatchSource.makeWriteSource(fileDescriptor: fd, queue: .main)
        fdUsers.enter()
        source.setEventHandler { [weak self] in self?.flush() }
        source.setCancelHandler { [fdUsers] in fdUsers.leave() }
        source.resume()
        writeSource = source
    }

    // MARK: Reading

    private func readAvailable() {
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            let count = buffer.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress, $0.count) }
            if count > 0 {
                buffer.withUnsafeBytes { engine.feed(UnsafeRawBufferPointer(rebasing: $0.prefix(count))) }
                continue
            }
            if count < 0, errno == EAGAIN || errno == EINTR { break }
            // EOF or EIO: nothing holds the tty open any more. The exit itself arrives through `exitSource`.
            stopIO()
            break
        }
        if clearRequested, engine.isAtGround {
            clearRequested = false
            clearScreen()
        }
        if clearHistoryAfterRedraw, engine.isAtGround, redrawFrom.map({ engine.inputStarts != $0 }) ?? true {
            engine.clear(screen: false)
            engine.anchorPromptAtTop()
            engine.pruneAnchors()
            clearHistoryAfterRedraw = false
            redrawFrom = nil
        }
        syncFromEngine()
        if searchState != nil { continueSearch() }
        onOutput()
    }

    private func childExited() {
        // What the shell wrote last is still in the pty.
        if readSource != nil { readAvailable() }
        stopIO()
        exitSource?.cancel()
        exitSource = nil
        ChildReaper.collect(pid) { [weak self] code in
            guard let self else { return }
            exitStatus = code ?? -1
            updateSecureInput()
            if hasForegroundJob { hasForegroundJob = false }
            if foregroundProcess != nil { foregroundProcess = nil }
            syncFromEngine()
            updateInputState()
            onOutput()
        }
    }

    /// The exit code, or 128 + the signal that ended it, as shells report it.
    static func exitCode(_ status: Int32) -> Int32 { ChildReaper.exitCode(status) }

    /// Stops reading and writing; the fd closes once its sources are gone, and nothing touches it after this.
    private func stopIO() {
        writeSource?.cancel()
        writeSource = nil
        readSource?.cancel()
        readSource = nil
        pending.removeAll()
        pendingOffset = 0
        fd = -1
    }

    // MARK: Size

    public func resize(cols: UInt16, rows: UInt16, cellWidth: CGFloat, cellHeight: CGFloat) {
        guard (cols, rows) != gridSize else { return }
        gridSize = (cols, rows)
        engine.resize(cols: cols, rows: rows, cellWidth: UInt32(cellWidth.rounded()), cellHeight: UInt32(cellHeight.rounded()))
        if fd >= 0 {
            _ = cpty_resize(fd, cols, rows, UInt16(CGFloat(cols) * cellWidth), UInt16(CGFloat(rows) * cellHeight))
        }
    }

    // MARK: State

    private func syncFromEngine() {
        if title != engine.title { title = engine.title }
        if workingDirectory != engine.workingDirectory {
            workingDirectory = engine.workingDirectory
            shareContext()
        }
        if phase != engine.phase {
            phase = engine.phase
            revealRunningLater()
        }
        if signals != engine.signals { signals = engine.signals }
        if searchState != engine.searchState { searchState = engine.searchState }
        if blocks != engine.blocks {
            blocks = engine.blocks
            recordCommands()
        }
        loadHistoryFileIfNeeded()
        let alt = engine.isAltScreen
        if isAltScreen != alt { isAltScreen = alt }
        refreshContextIfNeeded()

        guard fd >= 0 else { return }
        let group = tcgetpgrp(fd)
        let job = group > 0 && group != pid
        if hasForegroundJob != job { hasForegroundJob = job }
        let name = group > 0 ? processName(group) : nil
        if foregroundProcess != name { foregroundProcess = name }
        var modes = termios()
        let password = tcgetattr(fd, &modes) == 0 && modes.c_lflag & tcflag_t(ECHO) == 0 && modes.c_lflag & tcflag_t(ICANON) != 0
        if isReadingPassword != password { isReadingPassword = password }
        updateSecureInput()
        updateInputState()
    }

    /// Shows the running state only once a command outlived the delay; any other phase hides it at once.
    private func revealRunningLater() {
        runningReveal?.cancel()
        runningReveal = nil
        guard phase == .running else {
            if showsRunning { showsRunning = false }
            return
        }
        let reveal = DispatchWorkItem { [weak self] in
            guard let self, phase == .running else { return }
            showsRunning = true
            onOutput()
        }
        runningReveal = reveal
        DispatchQueue.main.asyncAfter(deadline: .now() + configuration.blocks.runningRevealDelay, execute: reveal)
    }

    private func writeStyle() {
        guard let styleFile else { return }
        do {
            try ShellIntegration.writeStyle(configuration.style, to: styleFile)
        } catch {
            NSLog("CarrierTerminal: could not tell the shell its style: \(error)")
        }
    }

    // MARK: History and completion

    /// ↑ on the editor's first line: the newest older command starting with what was typed. false when there is none,
    /// so the editor moves its cursor instead.
    @discardableResult
    public func showOlderCommand() -> Bool {
        guard isNativeInputActive, inputMenu == nil else { return false }
        let draft = browsing?.draft ?? inputText
        guard let index = history.older(than: browsing?.index, prefix: draft) else { return false }
        setInput(history.entries[index])
        browsing = (index, draft)
        return true
    }

    /// ↓ on the editor's last line while ↑ is in use: the next newer match, then what was typed. false otherwise.
    @discardableResult
    public func showNewerCommand() -> Bool {
        guard let current = browsing else { return false }
        if let index = history.newer(than: current.index, prefix: current.draft) {
            setInput(history.entries[index])
            browsing = (index, current.draft)
        } else {
            browsing = nil
            setInput(current.draft)
        }
        return true
    }

    /// → or ⌥→ at the end of the line: takes the suggestion, whole or up to its next word. false without one.
    @discardableResult
    public func acceptSuggestion(wholeLine: Bool = true) -> Bool {
        guard let suggestion else { return false }
        setInput(inputText + (wholeLine ? suggestion : Self.firstWord(of: suggestion)))
        updateSuggestion()
        return true
    }

    /// The suggestion's spaces, then up to and including its next space or slash.
    nonisolated static func firstWord(of text: String) -> String {
        let start = text.firstIndex { $0 != " " } ?? text.endIndex
        let end = text[start...].firstIndex { $0 == " " || $0 == "/" }.map(text.index(after:)) ?? text.endIndex
        return String(text[..<end])
    }

    /// Ctrl+R: opens the history list, filtered by `inputText`; again while open, it moves to the next older match.
    public func openHistoryMenu() {
        guard isNativeInputActive, configuration.input.historySize > 0 else { return }
        if inputMenu?.kind == .history { return moveMenuSelection(by: 1) }
        browsing = nil
        suggestion = nil
        inputMenu = InputMenu(kind: .history, items: historyMatches(), query: inputText, original: inputText)
    }

    /// Tab: completes the word at the end of `inputText`. One match goes straight in; several put in what they share
    /// and open the list. Again while the list is open, it moves to the next item. The search runs in the background
    /// (it can run git) and is dropped if the text changed meanwhile.
    public func complete() {
        guard isNativeInputActive, configuration.input.completions else { return }
        if inputMenu?.kind == .completion { return moveMenuSelection(by: 1) }
        let line = inputText
        let request = Completer.Request(line: line, directory: workingDirectory, path: engine.shellVariables["PATH"],
                                        limit: configuration.input.completionLimit)
        Self.completionQueue.async { [weak self] in
            let (word, items) = Completer.complete(request)
            DispatchQueue.main.async {
                guard let self, self.inputText == line, self.isNativeInputActive, self.inputMenu == nil else { return }
                self.showCompletions(items, for: word)
            }
        }
    }

    private static let completionQueue = DispatchQueue(label: "carrier-terminal.completion", qos: .userInitiated)

    private func showCompletions(_ items: [InputMenu.Item], for word: Completer.Word) {
        guard let first = items.first else { return }
        if items.count == 1 {
            setInput(word.before + first.replacement + (first.isWholeWord ? " " : ""))
            updateSuggestion()
            return
        }
        let shared = Self.sharedPrefix(items.map(\.replacement))
        let typed = shared.count >= Completer.rebuilt(word.value).count ? shared : word.raw
        setInput(word.before + typed)
        suggestion = nil
        inputMenu = InputMenu(kind: .completion, items: items, query: Completer.word(in: inputText).value.lastPathPart,
                              original: inputText, before: word.before, all: items)
    }

    /// The start every one of `texts` has in common.
    nonisolated static func sharedPrefix(_ texts: [String]) -> String {
        guard var shared = texts.first else { return "" }
        for text in texts.dropFirst() {
            shared = String(zip(shared, text).prefix { $0 == $1 }.map(\.0))
        }
        return shared
    }

    /// Positive goes down the list's order (older history, the next completion); negative goes back.
    public func moveMenuSelection(by delta: Int) {
        guard var menu = inputMenu, menu.items.isEmpty == false else { return }
        menu.selected = min(max(menu.selected + delta, 0), menu.items.count - 1)
        inputMenu = menu
    }

    /// Puts the selected item (or the one at `index`, for a click) in the editor and closes the list.
    /// A history item replaces the whole line, a completion the word. Nothing runs.
    public func acceptMenu(at index: Int? = nil) {
        guard let menu = inputMenu else { return }
        inputMenu = nil
        let chosen = index ?? menu.selected
        guard menu.items.indices.contains(chosen) else { return updateSuggestion() }
        let item = menu.items[chosen]
        switch menu.kind {
        case .history: setInput(item.replacement)
        case .completion: setInput(menu.before + item.replacement + (item.isWholeWord ? " " : ""))
        }
        updateSuggestion()
    }

    /// Esc: closes the list and gives the editor back what it had before it opened.
    public func closeMenu() {
        guard let menu = inputMenu else { return }
        inputMenu = nil
        setInput(menu.original)
        updateSuggestion()
    }

    /// The session's own edits (history, completion, suggestion). Any of them ends a ↑/↓ walk; `showOlderCommand` and
    /// `showNewerCommand` set it again after. The editor is updated now, not on SwiftUI's next pass, so a key typed in
    /// between lands on the new text.
    private func setInput(_ text: String) {
        isSettingInput = true
        inputText = text
        isSettingInput = false
        browsing = nil
        suggestion = nil
        (inputView as? CommandTextView)?.show(text)
    }

    /// The person edited the command: ↑/↓ starts over from it, an open list follows it, the suggestion too.
    private func inputChanged() {
        guard isSettingInput == false else { return }
        browsing = nil
        switch inputMenu?.kind {
        case .history:
            inputMenu?.items = historyMatches()
            inputMenu?.query = inputText
            inputMenu?.selected = 0
        case .completion:
            filterCompletions()
        case nil:
            break
        }
        updateSuggestion()
    }

    /// The open completions narrowed to what is typed after the word's start; closed when nothing is left or the
    /// word ended (a space).
    private func filterCompletions() {
        guard var menu = inputMenu, inputText.hasPrefix(menu.before) else { inputMenu = nil; return }
        let word = Completer.word(in: inputText)
        guard word.before == menu.before else { inputMenu = nil; return }
        let typed = Completer.rebuilt(word.value).lowercased()
        menu.items = menu.all.filter { $0.replacement.lowercased().hasPrefix(typed) }
        guard menu.items.isEmpty == false else { inputMenu = nil; return }
        menu.query = word.value.lastPathPart
        menu.selected = 0
        inputMenu = menu
    }

    private func updateSuggestion() {
        var found: String?
        if configuration.input.autosuggestions, inputMenu == nil, inputText.isEmpty == false, inputText.contains("\n") == false,
           let index = history.older(than: nil, prefix: inputText) {
            found = String(history.entries[index].dropFirst(inputText.count))
        }
        if suggestion != found { suggestion = found }
    }

    func historyMatches() -> [InputMenu.Item] {
        history.search(inputText, limit: configuration.input.historyMenuMatches)
            .map { InputMenu.Item(display: $0, kind: .history, replacement: $0) }
    }

    /// Every command that started since the last call goes into the history, whichever way it was typed.
    private func recordCommands() {
        // Once finished: a command of several lines grows a line at a time while it runs (bash).
        let new = blocks.drop { block in recordedBlock.map { block.id <= $0 } ?? false }.prefix { $0.finishedAt != nil }
        guard let last = new.last else { return }
        // Only what the shell reported running: a block some output printed would put its command one ↑ away.
        for block in new where block.isReportedByShell { history.add(block.command) }
        recordedBlock = last.id
        browsing = nil
    }

    /// Reads the shell's history file once it reports one (in the background: it can be megabytes), and puts it
    /// before what ran here.
    private func loadHistoryFileIfNeeded() {
        guard configuration.input.historySize > 0, let path = engine.shellVariables["HISTFILE"], path.isEmpty == false,
              path != historyFile else { return }
        historyFile = path
        let kind = shellKind ?? .zsh
        let maxBytes = configuration.input.historyFileMaxBytes
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let commands = CommandHistory.read(at: path, shell: kind, maxBytes: maxBytes)
            DispatchQueue.main.async {
                guard let self, self.historyFile == path else { return }
                self.history.prepend(commands)
                self.browsing = nil
                self.updateSuggestion()
            }
        }
    }

    private func resizeHistory() {
        var resized = CommandHistory(limit: configuration.input.historySize)
        resized.prepend(history.entries)
        history = resized
        browsing = nil
        inputMenu = nil
        // Read the file again at the next prompt: a bigger history has room for more of it, and repeats merge.
        historyFile = nil
    }

    // MARK: Context

    /// Reads the context again when what it depends on changed: the folder, the shell's variables, a finished command.
    private func refreshContextIfNeeded() {
        let input = ContextInput(directory: workingDirectory, shellVariables: engine.shellVariables,
                                 // Only the last block can still be running.
                                 commandCount: blocks.count - (blocks.last?.finishedAt == nil ? 1 : 0))
        guard input != contextInput else { return }
        contextInput = input
        refreshContext()
    }

    private func refreshContext() {
        guard let input = contextInput else { return }
        let chips = Set(configuration.input.chips)
        guard chips.isEmpty == false else { return }
        contextProbe.request(input, chips: chips) { [weak self] context in
            guard let self, self.context != context else { return }
            self.context = context
            shareContext()
        }
    }

    /// The engine copies this into each block it opens: the block's header shows where it ran.
    private func shareContext() {
        engine.currentContext = CommandContext(directory: workingDirectory, prompt: context)
    }

    private func updateInputState() {
        let state = Self.inputState(style: configuration.style, expectsPrompts: expectsPrompts, phase: phase,
                                    isAltScreen: isAltScreen, hasExited: exitStatus != nil, hasForegroundJob: hasForegroundJob)
        if showsInputPanel != state.panel { showsInputPanel = state.panel }
        guard isNativeInputActive != state.active else { return }
        isNativeInputActive = state.active
        if state.active == false {
            inputMenu = nil
            browsing = nil
            suggestion = nil
        }
        routeFocus()
    }

    /// When the input panel shows and when the native editor takes the keys, from everything that decides it.
    /// The panel needs the `carrier` style, a shell that reports its prompt, no full-screen program and a live shell;
    /// the editor also needs the shell waiting at its prompt with nothing else owning the terminal.
    nonisolated static func inputState(style: TerminalStyle, expectsPrompts: Bool, phase: CommandPhase,
                                       isAltScreen: Bool, hasExited: Bool, hasForegroundJob: Bool) -> (panel: Bool, active: Bool) {
        let reportsPrompts = expectsPrompts || phase != .unknown
        let panel = style == .carrier && reportsPrompts && isAltScreen == false && hasExited == false
        let atPrompt = (phase == .input || phase == .prompt) && hasForegroundJob == false
        return (panel, panel && atPrompt)
    }

    /// Gives this pane the keys: the editor while the shell waits, the grid while a program runs (after the find bar
    /// closes, or when the host switches panes).
    public func focus() {
        // asked before the view is in a window (a pane just made): the keys are given when it arrives
        guard let window = gridView?.window ?? inputView?.window else { focusPending = true; return }
        focusPending = false
        if isNativeInputActive, let inputView {
            window.makeFirstResponder(inputView)
        } else if let gridView {
            window.makeFirstResponder(gridView)
        }
    }

    /// Keys follow the phase: the editor while the shell waits, the grid while a program runs.
    /// Only when this session already has the focus; a click elsewhere keeps it there.
    private func routeFocus() {
        guard let window = gridView?.window ?? inputView?.window else { return }
        let responder = window.firstResponder
        guard responder === gridView || responder === inputView else { return }
        if isNativeInputActive, let inputView {
            window.makeFirstResponder(inputView)
        } else if let gridView {
            window.makeFirstResponder(gridView)
        }
    }

    private func processName(_ pid: pid_t) -> String? {
        var name = [CChar](repeating: 0, count: 256)
        guard proc_name(pid, &name, UInt32(name.count)) > 0 else { return nil }
        return String(cString: name)
    }
}

private func withCStrings<R>(_ strings: [String], _ body: (UnsafePointer<UnsafeMutablePointer<CChar>?>) -> R) -> R {
    var pointers: [UnsafeMutablePointer<CChar>?] = strings.map { strdup($0) }
    pointers.append(nil)
    defer { pointers.forEach { free($0) } }
    return pointers.withUnsafeBufferPointer { body($0.baseAddress!) }
}

