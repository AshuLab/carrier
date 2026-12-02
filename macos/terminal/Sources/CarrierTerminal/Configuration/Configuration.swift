import CoreGraphics
import Foundation

/// Everything a host can set on a terminal, in one value.
/// Create a session with it, change `session.configuration` to apply it live, encode it to save it.
/// Each group reads tolerantly: a key missing from saved JSON keeps its default, so new settings never break old files.
/// Numbers are clamped to their ranges by `validated()`, which the session applies to every value it is given.
/// To add a setting: a field with its default in its group, its key in that group's decoder, its range in `validated()`
/// if it is a number, and its row in docs/configuration.md.
public struct TerminalConfiguration: Equatable, Codable, Sendable {
    /// Ours (as in Warp) or a common terminal: the one choice that decides how a pane works.
    public var style: TerminalStyle = .carrier
    public var appearance = Appearance()
    public var blocks = Blocks()
    public var input = Input()
    public var behavior = Behavior()
    /// Read when the shell starts; changing it later affects only new sessions.
    public var shell = Shell()

    public init() {}

    // MARK: Groups

    /// How the grid looks.
    public struct Appearance: Equatable, Codable, Sendable {
        public var theme: TerminalTheme = .dark
        /// A font family ("Fira Code") or a font name ("FiraCode-Regular"); nil is the system monospaced font.
        public var fontName: String?
        public var fontSize: CGFloat = 14
        /// Fonts tried, in order, for a character the font lacks, before the system's own fallback: the Nerd Font
        /// icons of prompts and status lines live in the Private Use Area, which no system font draws. A font that is
        /// not installed is skipped.
        public var fallbackFonts = ["Symbols Nerd Font Mono", "Symbols Nerd Font"]
        public var ligatures = true
        public var cursorShape: CursorShape = .block
        /// Never blinks with Reduce Motion, nor in an unfocused pane.
        public var cursorBlink = true
        /// Seconds the cursor stays on, then off.
        public var cursorBlinkInterval: Double = 0.6
        /// Between the pane's edges and the grid, in points.
        public var horizontalPadding: CGFloat = 10
        public var verticalPadding: CGFloat = 8
        /// The pane's own background: 1 is solid, 0 lets the host's view behind it show (its glass or material);
        /// cells a program gave a background stay solid. The host must make what is behind it worth seeing.
        public var backgroundOpacity: Double = 1
        /// Text is made at least this readable against its background (WCAG contrast ratio, 1 to 21); 1 leaves every
        /// colour as the program asked.
        public var minimumContrast: Double = 1

        public static let opacityRange: ClosedRange<Double> = 0...1
        public static let minimumContrastRange: ClosedRange<Double> = 1...21
        public static let fontSizeRange: ClosedRange<CGFloat> = 9...24
        /// What one zoom step (⌘+, ⌘−) adds or takes from `fontSize`; ⌘0 goes back to the default size.
        public static let fontSizeStep: CGFloat = 1
        public static let paddingRange: ClosedRange<CGFloat> = 0...32
        public static let cursorBlinkIntervalRange: ClosedRange<Double> = 0.2...2

        public init() {}
    }

    /// How command blocks are drawn.
    public struct Blocks: Equatable, Codable, Sendable {
        /// Room inside each block, above its header and below its output, in points; 0 is Warp's compact mode.
        public var spacing: CGFloat = 8
        /// A hairline between blocks.
        public var showDividers = true
        /// The hairline is the foreground at this opacity.
        public var dividerOpacity: Double = 0.12
        /// Which blocks get the coloured bar at their left edge, by how they ended.
        public var statusBars = StatusBars()
        public var statusBarWidth: CGFloat = 3
        /// The bar's colours; nil follows the theme's ANSI green, red and yellow.
        public var colors: BlockColors?
        public var hover = BlockHover()
        /// A failed block gets a faint background in its `failed` colour, as in Warp.
        public var tintFailures = true
        /// In the `carrier` style, the header line shows the block's duration after its context.
        public var showDuration = true
        /// Pinned command: while a block's output fills the pane and its header scrolled away, the header stays pinned
        /// at the top (click it to go back to the block's start), as Warp's sticky command header.
        public var pinCommand = true

        public static let spacingRange: ClosedRange<CGFloat> = 0...24
        public static let statusBarWidthRange: ClosedRange<CGFloat> = 1...6
        public static let opacityRange: ClosedRange<Double> = 0...1

        public init() {}
    }

    /// What is shown around the command line in the `carrier` style.
    public struct Input: Equatable, Codable, Sendable {
        /// The context shown above the command line, in this order; a chip not listed is not shown.
        /// A chip with nothing to show (no git repository, no node) hides itself.
        public var chips: [ContextChip] = ContextChip.defaultOrder
        /// Commands the editor remembers for ↑/↓ and Ctrl+R: the shell's history file, then this session's. 0 turns
        /// the history off (the file is not read).
        public var historySize = 10_000
        /// The rest of the newest command starting with what is typed, dimmed after the cursor; → takes it, ⌥→ a word.
        public var autosuggestions = true
        /// Tab completes the word before the cursor: paths, commands, git subcommands and branches.
        public var completions = true

        public static let historySizeRange: ClosedRange<Int> = 0...100_000

        public init() {}
    }

    /// What keys, the mouse and the history do.
    public struct Behavior: Equatable, Codable, Sendable {
        public var scrollbackBytes = 10_000_000
        public var optionAsAlt: OptionAsAlt = .off
        /// Selecting text puts it on the clipboard.
        public var copyOnSelect = false
        /// Whether a program may put text on the clipboard (OSC 52, as nvim and tmux do, over ssh too). Even with
        /// `allow`, a pane that does not have the keys asks: copying is something done in the pane in use. Reading
        /// the clipboard is never allowed: a program could take whatever was copied last.
        public var clipboardWrite: ClipboardWrite = .allow
        /// When macOS keeps other apps from reading the keys typed here (Secure Keyboard Entry).
        public var secureKeyboardEntry: SecureKeyboardEntry = .passwords
        /// Ask before pasting text that would run: line breaks, to a program that did not ask for bracketed paste.
        public var confirmUnsafePaste = true
        /// What a program's bell (BEL) does in the pane. Either way `TerminalSession.signals.bellAt` is set, and a host
        /// with `TerminalView.onBell` does its own instead.
        public var bell: BellStyle = .sound

        public static let scrollbackRange: ClosedRange<Int> = 100_000...1_000_000_000

        public init() {}
    }

    /// The process the pane runs.
    public struct Shell: Equatable, Codable, Sendable {
        /// nil is `$SHELL`, then /bin/zsh.
        public var path: String?
        /// nil starts a login shell (argv[0] "-zsh"), as Terminal.app does.
        public var arguments: [String]?
        /// Added to the app's environment, overriding what it already has.
        public var environment: [String: String] = [:]
        /// Taken out of the app's environment before `environment` is added: names, or a prefix ending in `*`
        /// (`CLAUDE_*`). For variables a shell started from this app must not inherit, such as another agent
        /// session's; `environment` can still give one back.
        public var unsetEnvironment: [String] = []
        /// nil is `$HOME`.
        public var workingDirectory: String?
        /// Where the shell hooks (prompt marks, folder) are written, for zsh, bash and fish. nil runs the shell without them:
        /// no blocks and no native input, a classic terminal.
        public var integrationDirectory: String?

        public init() {}
    }

    // MARK: Derived

    public var blockColors: BlockColors { blocks.colors ?? BlockColors(theme: appearance.theme) }
    /// The hover's fill, for the renderer and for host controls drawn on top of it.
    public var hoverColor: RGB {
        blocks.hover.color ?? appearance.theme.background.mixed(with: appearance.theme.foreground, by: FixedStyle.hoverTint)
    }
    public var hoverBorderColor: RGB { hoverColor.darkened(by: FixedStyle.hoverBorderDarkening) }

    /// Every number inside its range and a theme with its 16 colours, whatever the value came from.
    public func validated() -> TerminalConfiguration {
        var value = self
        value.appearance.fontSize = clamp(appearance.fontSize, Appearance.fontSizeRange)
        value.appearance.horizontalPadding = clamp(appearance.horizontalPadding, Appearance.paddingRange)
        value.appearance.verticalPadding = clamp(appearance.verticalPadding, Appearance.paddingRange)
        value.appearance.theme = appearance.theme.repaired()
        value.appearance.backgroundOpacity = clamp(appearance.backgroundOpacity, Appearance.opacityRange)
        value.appearance.minimumContrast = clamp(appearance.minimumContrast, Appearance.minimumContrastRange)
        value.blocks.spacing = clamp(blocks.spacing, Blocks.spacingRange)
        value.blocks.statusBarWidth = clamp(blocks.statusBarWidth, Blocks.statusBarWidthRange)
        value.blocks.hover.margin = clamp(blocks.hover.margin, BlockHover.marginRange)
        value.blocks.hover.cornerRadius = clamp(blocks.hover.cornerRadius, BlockHover.cornerRadiusRange)
        value.blocks.dividerOpacity = clamp(blocks.dividerOpacity, Blocks.opacityRange)
        value.appearance.cursorBlinkInterval = clamp(appearance.cursorBlinkInterval, Appearance.cursorBlinkIntervalRange)
        // Each chip once, in its first place.
        var seen = Set<ContextChip>()
        value.input.chips = input.chips.filter { seen.insert($0).inserted }
        value.input.historySize = min(max(input.historySize, Input.historySizeRange.lowerBound), Input.historySizeRange.upperBound)
        value.behavior.scrollbackBytes = min(max(behavior.scrollbackBytes, Behavior.scrollbackRange.lowerBound), Behavior.scrollbackRange.upperBound)
        return value
    }
}

private func clamp<Value: BinaryFloatingPoint>(_ value: Value, _ range: ClosedRange<Value>) -> Value {
    value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : range.lowerBound
}

// MARK: Values

public struct RGB: Equatable, Hashable, Codable, Sendable {
    public var r: UInt8, g: UInt8, b: UInt8
    public init(_ r: UInt8, _ g: UInt8, _ b: UInt8) { self.r = r; self.g = g; self.b = b }
    /// `0xRRGGBB`.
    public init(hex: UInt32) { self.init(UInt8(hex >> 16 & 0xFF), UInt8(hex >> 8 & 0xFF), UInt8(hex & 0xFF)) }

    public var cgColor: CGColor { CGColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1) }

    /// `amount` of the way from this colour to `other`.
    public func mixed(with other: RGB, by amount: Double) -> RGB {
        func mix(_ a: UInt8, _ b: UInt8) -> UInt8 { UInt8((Double(a) * (1 - amount) + Double(b) * amount).rounded()) }
        return RGB(mix(r, other.r), mix(g, other.g), mix(b, other.b))
    }

    public func darkened(by amount: Double) -> RGB { mixed(with: RGB(0, 0, 0), by: amount) }

    /// WCAG relative luminance, 0 (black) to 1 (white).
    var luminance: Double {
        func channel(_ value: UInt8) -> Double {
            let c = Double(value) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }

    /// WCAG contrast ratio with `other`, 1 to 21.
    func contrast(with other: RGB) -> Double {
        let (a, b) = (luminance, other.luminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// This colour, moved toward black or white (whichever is further from `background`) only as far as it takes to
    /// reach `ratio`; as far as it goes when even black or white falls short.
    func readable(on background: RGB, ratio: Double) -> RGB {
        guard ratio > 1, contrast(with: background) < ratio else { return self }
        let target = background.luminance > 0.5 ? RGB(0, 0, 0) : RGB(255, 255, 255)
        for step in 1...20 {
            let candidate = mixed(with: target, by: Double(step) / 20)
            if candidate.contrast(with: background) >= ratio { return candidate }
        }
        return target
    }
}

public struct TerminalTheme: Equatable, Hashable, Codable, Sendable {
    public var foreground: RGB
    public var background: RGB
    /// nil draws the cursor in the foreground colour.
    public var cursor: RGB?
    /// The text under a block cursor; nil is the background colour.
    public var cursorText: RGB?
    /// Bold text in the default colour; nil keeps it the foreground. A colour a program gave stays its own.
    public var bold: RGB?
    public var selection: RGB
    /// ANSI 0–15.
    public var palette: [RGB]
    /// The matches of a search; nil is the palette's yellow over the background.
    public var searchMatch: RGB?
    /// The match the search is on; nil is the palette's bright yellow.
    public var searchCurrent: RGB?

    public init(foreground: RGB, background: RGB, cursor: RGB? = nil, cursorText: RGB? = nil, bold: RGB? = nil,
                selection: RGB, palette: [RGB], searchMatch: RGB? = nil, searchCurrent: RGB? = nil) {
        self.foreground = foreground; self.background = background; self.cursor = cursor
        self.cursorText = cursorText; self.bold = bold
        self.selection = selection; self.palette = palette
        self.searchMatch = searchMatch; self.searchCurrent = searchCurrent
    }

    /// The search's colours, resolved: the theme's own when it sets none, so a host can show what a theme that follows them gives.
    public var searchColors: (match: RGB, current: RGB) {
        (searchMatch ?? background.mixed(with: palette[3], by: FixedStyle.searchMatchTint), searchCurrent ?? palette[11])
    }

    /// A palette that is not 16 colours long (hand-edited JSON) takes the missing ones from the dark theme.
    func repaired() -> TerminalTheme {
        guard palette.count != 16 else { return self }
        var theme = self
        theme.palette = (0..<16).map { $0 < palette.count ? palette[$0] : TerminalTheme.dark.palette[$0] }
        return theme
    }

    public static let dark = TerminalTheme(
        foreground: RGB(hex: 0xD8DEE9), background: RGB(hex: 0x1E2128), selection: RGB(hex: 0x3B4252),
        palette: [0x2E3440, 0xE06C75, 0x98C379, 0xE5C07B, 0x61AFEF, 0xC678DD, 0x56B6C2, 0xD8DEE9,
                  0x5C6370, 0xFF7A85, 0xB5E890, 0xFFD68A, 0x82C4FF, 0xDE9BF0, 0x7FD4DE, 0xFFFFFF].map(RGB.init(hex:))
    )

    public static let light = TerminalTheme(
        foreground: RGB(hex: 0x2E3440), background: RGB(hex: 0xFAFAFA), selection: RGB(hex: 0xD8DEE9),
        palette: [0x2E3440, 0xC0392B, 0x3C8D3F, 0xB7791F, 0x2B6CB0, 0x8E44AD, 0x16818C, 0xB0B7C3,
                  0x5C6370, 0xE74C3C, 0x4CAF50, 0xD69E2E, 0x3182CE, 0xA55EC7, 0x1BA3B0, 0x2E3440].map(RGB.init(hex:))
    )
}

public struct BlockColors: Equatable, Hashable, Codable, Sendable {
    public var succeeded: RGB, failed: RGB, running: RGB

    public init(succeeded: RGB, failed: RGB, running: RGB) {
        self.succeeded = succeeded; self.failed = failed; self.running = running
    }

    /// The theme's own ANSI green, red and yellow.
    public init(theme: TerminalTheme) {
        let palette = theme.repaired().palette
        self.init(succeeded: palette[2], failed: palette[1], running: palette[3])
    }

    func color(for span: BlockSpan) -> RGB {
        if span.isRunning { return running }
        return span.block.exitCode.map { $0 == 0 ? succeeded : failed } ?? succeeded
    }
}

/// The status bar, on or off for each way a block can be. Off for the ones that went well, as in Warp: the bar then
/// only says something when something needs a look.
public struct StatusBars: Equatable, Hashable, Codable, Sendable {
    public var succeeded = false
    public var failed = true
    public var running = true

    public init(succeeded: Bool = false, failed: Bool = true, running: Bool = true) {
        self.succeeded = succeeded; self.failed = failed; self.running = running
    }

    /// Whether `span` gets a bar. A block that ended without an exit code counts as succeeded; a running one shows
    /// its bar only once the session reveals it (`showsRunning`), so a quick command never flashes one.
    func shows(_ span: BlockSpan, showsRunning: Bool = true) -> Bool {
        if span.isRunning { return running && showsRunning }
        if let code = span.block.exitCode, code != 0 { return failed }
        return succeeded
    }
}

/// How the block under the pointer is painted.
public struct BlockHover: Equatable, Hashable, Codable, Sendable {
    /// nil is the foreground at 5 % over the background.
    public var color: RGB?
    /// A hairline in a darker shade of the colour.
    public var border = false
    /// Inset from the pane's edges and the neighbouring blocks; above 0 the hover becomes a rounded card.
    public var margin: CGFloat = 0
    /// The card's corners, used when `margin` is above 0; never more than half its height.
    public var cornerRadius: CGFloat = 6

    public static let marginRange: ClosedRange<CGFloat> = 0...16
    public static let cornerRadiusRange: ClosedRange<CGFloat> = 0...16

    public init() {}
}

/// How a pane works.
public enum TerminalStyle: String, CaseIterable, Codable, Sendable {
    /// Ours, as in Warp: a native editor pinned under the grid with the context chips, each command a block with a
    /// header (the context when it ran, its duration) and the command in bold, blocks growing upward, and the
    /// shell's own prompt hidden (only inside this terminal; the person's dotfiles are untouched).
    case carrier
    /// A common terminal: the shell's own prompt and line editor in the grid. Blocks still follow `blocks`.
    case classic
}

public enum CursorShape: String, CaseIterable, Codable, Sendable { case block, bar, underline }

/// Which Option key sends Alt (an ESC prefix) instead of composing a character.
public enum OptionAsAlt: String, CaseIterable, Codable, Sendable { case off, left, right, both }

/// Secure Keyboard Entry, while the pane has the keys: `passwords` only while a program reads a password (the
/// terminal stops echoing what is typed, as `sudo` and `ssh` do), `always` the whole time.
public enum SecureKeyboardEntry: String, CaseIterable, Codable, Sendable { case off, passwords, always }

/// A program writing to the clipboard (OSC 52): `allow` in the pane in use (a pane in the background asks), `ask`
/// every time, `deny` never.
public enum ClipboardWrite: String, CaseIterable, Codable, Sendable { case allow, ask, deny }

/// A bell: the system's alert sound, a short flash over the pane, both, or nothing.
public enum BellStyle: String, CaseIterable, Codable, Sendable { case sound, visual, both, off }

/// What the keyboard's scrolling does (`TerminalSession.scroll(_:)`).
public enum ScrollAction: Sendable { case pageUp, pageDown, top, bottom, previousPrompt, nextPrompt }

// MARK: Tolerant decoding
// Each type decodes key by key: a key that is missing, or that this build cannot read (an enum value it does not
// know, a colour with a channel missing), keeps its default. One bad key never rejects the whole file.

extension KeyedDecodingContainer {
    /// The value at `key`, or nil when it is missing or unreadable; an unreadable one is logged.
    func lenient<T: Decodable>(_ type: T.Type, _ key: Key) -> T? {
        guard contains(key) else { return nil }
        do {
            return try decodeIfPresent(type, forKey: key)
        } catch {
            NSLog("CarrierTerminal: ignoring the setting '\(key.stringValue)', it cannot be read: \(error)")
            return nil
        }
    }
}

extension TerminalTheme {
    private enum CodingKeys: String, CodingKey {
        case foreground, background, cursor, cursorText, bold, selection, palette, searchMatch, searchCurrent
    }

    /// A colour missing or unreadable takes the dark theme's; a palette of the wrong length is completed by `validated()`.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let base = TerminalTheme.dark
        self.init(
            foreground: values.lenient(RGB.self, .foreground) ?? base.foreground,
            background: values.lenient(RGB.self, .background) ?? base.background,
            cursor: values.lenient(RGB.self, .cursor),
            cursorText: values.lenient(RGB.self, .cursorText),
            bold: values.lenient(RGB.self, .bold),
            selection: values.lenient(RGB.self, .selection) ?? base.selection,
            palette: values.lenient([RGB].self, .palette) ?? base.palette,
            searchMatch: values.lenient(RGB.self, .searchMatch),
            searchCurrent: values.lenient(RGB.self, .searchCurrent)
        )
    }
}

extension BlockColors {
    private enum CodingKeys: String, CodingKey { case succeeded, failed, running }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let base = BlockColors(theme: .dark)
        self.init(
            succeeded: values.lenient(RGB.self, .succeeded) ?? base.succeeded,
            failed: values.lenient(RGB.self, .failed) ?? base.failed,
            running: values.lenient(RGB.self, .running) ?? base.running
        )
    }
}

extension TerminalConfiguration {
    private enum CodingKeys: String, CodingKey { case style, appearance, blocks, input, behavior, shell }

    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        style = values.lenient(TerminalStyle.self, .style) ?? style
        appearance = values.lenient(Appearance.self, .appearance) ?? appearance
        blocks = values.lenient(Blocks.self, .blocks) ?? blocks
        input = values.lenient(Input.self, .input) ?? input
        behavior = values.lenient(Behavior.self, .behavior) ?? behavior
        shell = values.lenient(Shell.self, .shell) ?? shell
    }
}

extension TerminalConfiguration.Appearance {
    private enum CodingKeys: String, CodingKey {
        case theme, fontName, fontSize, ligatures, cursorShape, cursorBlink, cursorBlinkInterval, horizontalPadding, verticalPadding
        case backgroundOpacity, minimumContrast, fallbackFonts
    }

    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        theme = values.lenient(TerminalTheme.self, .theme) ?? theme
        fontName = values.lenient(String.self, .fontName)
        fontSize = values.lenient(CGFloat.self, .fontSize) ?? fontSize
        ligatures = values.lenient(Bool.self, .ligatures) ?? ligatures
        cursorShape = values.lenient(CursorShape.self, .cursorShape) ?? cursorShape
        cursorBlink = values.lenient(Bool.self, .cursorBlink) ?? cursorBlink
        cursorBlinkInterval = values.lenient(Double.self, .cursorBlinkInterval) ?? cursorBlinkInterval
        horizontalPadding = values.lenient(CGFloat.self, .horizontalPadding) ?? horizontalPadding
        verticalPadding = values.lenient(CGFloat.self, .verticalPadding) ?? verticalPadding
        backgroundOpacity = values.lenient(Double.self, .backgroundOpacity) ?? backgroundOpacity
        minimumContrast = values.lenient(Double.self, .minimumContrast) ?? minimumContrast
        fallbackFonts = values.lenient([String].self, .fallbackFonts) ?? fallbackFonts
    }
}

extension TerminalConfiguration.Blocks {
    private enum CodingKeys: String, CodingKey {
        case spacing, showDividers, dividerOpacity, statusBars, statusBarWidth, colors, hover, tintFailures, showDuration, pinCommand
    }

    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        spacing = values.lenient(CGFloat.self, .spacing) ?? spacing
        showDividers = values.lenient(Bool.self, .showDividers) ?? showDividers
        dividerOpacity = values.lenient(Double.self, .dividerOpacity) ?? dividerOpacity
        statusBars = values.lenient(StatusBars.self, .statusBars) ?? statusBars
        statusBarWidth = values.lenient(CGFloat.self, .statusBarWidth) ?? statusBarWidth
        colors = values.lenient(BlockColors.self, .colors)
        hover = values.lenient(BlockHover.self, .hover) ?? hover
        tintFailures = values.lenient(Bool.self, .tintFailures) ?? tintFailures
        showDuration = values.lenient(Bool.self, .showDuration) ?? showDuration
        pinCommand = values.lenient(Bool.self, .pinCommand) ?? pinCommand
    }
}

extension TerminalConfiguration.Input {
    private enum CodingKeys: String, CodingKey { case chips, historySize, autosuggestions, completions }

    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        // Read as names: a chip this build does not know is skipped, the rest keep their order.
        if let names = values.lenient([String].self, .chips) {
            chips = names.compactMap(ContextChip.init(rawValue:))
        }
        historySize = values.lenient(Int.self, .historySize) ?? historySize
        autosuggestions = values.lenient(Bool.self, .autosuggestions) ?? autosuggestions
        completions = values.lenient(Bool.self, .completions) ?? completions
    }
}

extension TerminalConfiguration.Behavior {
    private enum CodingKeys: String, CodingKey {
        case scrollbackBytes, optionAsAlt, copyOnSelect, clipboardWrite, secureKeyboardEntry, confirmUnsafePaste, bell
    }

    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        scrollbackBytes = values.lenient(Int.self, .scrollbackBytes) ?? scrollbackBytes
        optionAsAlt = values.lenient(OptionAsAlt.self, .optionAsAlt) ?? optionAsAlt
        copyOnSelect = values.lenient(Bool.self, .copyOnSelect) ?? copyOnSelect
        clipboardWrite = values.lenient(ClipboardWrite.self, .clipboardWrite) ?? clipboardWrite
        secureKeyboardEntry = values.lenient(SecureKeyboardEntry.self, .secureKeyboardEntry) ?? secureKeyboardEntry
        confirmUnsafePaste = values.lenient(Bool.self, .confirmUnsafePaste) ?? confirmUnsafePaste
        bell = values.lenient(BellStyle.self, .bell) ?? bell
    }
}

extension TerminalConfiguration.Shell {
    private enum CodingKeys: String, CodingKey { case path, arguments, environment, unsetEnvironment, workingDirectory, integrationDirectory }

    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        path = values.lenient(String.self, .path)
        arguments = values.lenient([String].self, .arguments)
        environment = values.lenient([String: String].self, .environment) ?? environment
        unsetEnvironment = values.lenient([String].self, .unsetEnvironment) ?? unsetEnvironment
        workingDirectory = values.lenient(String.self, .workingDirectory)
        integrationDirectory = values.lenient(String.self, .integrationDirectory)
    }
}

extension StatusBars {
    private enum CodingKeys: String, CodingKey { case succeeded, failed, running }

    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        succeeded = values.lenient(Bool.self, .succeeded) ?? succeeded
        failed = values.lenient(Bool.self, .failed) ?? failed
        running = values.lenient(Bool.self, .running) ?? running
    }
}

extension BlockHover {
    private enum CodingKeys: String, CodingKey { case color, border, margin, cornerRadius }

    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        color = values.lenient(RGB.self, .color)
        border = values.lenient(Bool.self, .border) ?? border
        margin = values.lenient(CGFloat.self, .margin) ?? margin
        cornerRadius = values.lenient(CGFloat.self, .cornerRadius) ?? cornerRadius
    }
}
