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
    /// The find bar's look.
    public var find = Find()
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
        /// Draws every glyph a little heavier, as Ghostty's `font-thicken`: the same text with a thin stroke along its outline.
        public var thickenFont = false
        /// Faint text (SGR 2): its colour at this opacity.
        public var faintOpacity: Double = 0.5
        /// The bar and underline cursor shapes, in points.
        public var cursorThickness: CGFloat = 2
        /// The outline of the hollow cursor an unfocused pane draws, in points.
        public var unfocusedCursorStroke: CGFloat = 1
        /// The line under underlined text and through struck-through text, in points.
        public var underlineThickness: CGFloat = 1
        public var strikethroughThickness: CGFloat = 1
        /// How much of the palette's yellow a search match mixes into the background when the theme sets no `searchMatch`.
        public var searchMatchTint: Double = 0.35
        /// The least contrast text keeps over a search highlight (WCAG ratio, 1 to 21).
        public var searchTextContrast: Double = 4.5
        /// The height of a row as a multiple of the font's own line height: 1 is as tall as the font, above it adds room between rows
        /// (half above each row's text and half below).
        /// The cursor, the selection, the blocks, the status bars, the pointer's hits and the command line follow it.
        public var lineHeight: Double = 1
        /// Bold text in one of the palette's first eight colours (ANSI 0-7) is drawn in the bright one (8-15), as many terminals do.
        /// A colour a program gave in full RGB, the default colour and the 256-colour cube stay as they are.
        public var boldAsBright = false

        public static let lineHeightRange: ClosedRange<Double> = 1...1.6
        /// A row's height: the font's own line height times `lineHeight`, rounded up to a whole point; never less than the font's own.
        static func rowHeight(natural: CGFloat, multiplier: Double) -> CGFloat { max(ceil(natural * CGFloat(multiplier)), natural) }
        public static let opacityRange: ClosedRange<Double> = 0...1
        public static let minimumContrastRange: ClosedRange<Double> = 1...21
        public static let fontSizeRange: ClosedRange<CGFloat> = 9...24
        /// What one zoom step (⌘+, ⌘−) adds or takes from `fontSize`; ⌘0 goes back to the default size.
        public static let fontSizeStep: CGFloat = 1
        public static let paddingRange: ClosedRange<CGFloat> = 0...32
        public static let cursorBlinkIntervalRange: ClosedRange<Double> = 0.2...2
        public static let faintOpacityRange: ClosedRange<Double> = 0.1...1
        public static let cursorThicknessRange: ClosedRange<CGFloat> = 1...6
        public static let unfocusedCursorStrokeRange: ClosedRange<CGFloat> = 1...4
        /// For both the underline and the strikethrough.
        public static let decorationThicknessRange: ClosedRange<CGFloat> = 1...4
        public static let searchMatchTintRange: ClosedRange<Double> = 0...1
        /// The contrast over a search highlight uses the same range as `minimumContrast`.
        public static let searchTextContrastRange: ClosedRange<Double> = minimumContrastRange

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
        /// A failed block's background: its `failed` colour at this opacity.
        public var failureTintOpacity: Double = 0.08
        /// The divider's thickness, in points; the pinned bar's divider is the same.
        public var dividerThickness: CGFloat = 1
        /// Between the status bar and the first column of text, in points.
        public var statusBarGap: CGFloat = 3
        /// Room the status bar leaves above and below the block's content, in points.
        public var statusBarInset: CGFloat = 1
        /// The block header line (context, duration): this many points under the terminal's font size.
        public var headerFontStep: CGFloat = 2
        /// Between the header line and the command, in points.
        public var headerGap: CGFloat = 3
        /// The header line's text: the foreground at this opacity.
        public var headerOpacity: Double = 0.5
        /// A command shows as running (its bar, its cursor row, the input panel's running state) only after this long, in seconds:
        /// one that ends sooner (cd, ls) never flickers through a running state.
        public var runningRevealDelay: Double = 0.25
        /// The pinned command bar: room above and below its text, in points.
        public var pinnedInset: CGFloat = 6
        /// The folded tab's size and corner radius, and the strokes of its border and its chevron, in points.
        public var foldedTabWidth: CGFloat = 30
        public var foldedTabHeight: CGFloat = 16
        public var foldedTabCornerRadius: CGFloat = 4
        public var foldedTabBorderWidth: CGFloat = 1
        public var chevronWidth: CGFloat = 1.5
        /// The bar on a block's header line while the pointer is on the block (Copy Output, Run Again, More), and the pinned command's bar with its
        /// fold. `carrier` style only: the `classic` one has no bar. Off, the menu on a right click still works.
        public var showBar = true
        /// What a block offers, in the bar and in the right-click menu; one that is not listed is not shown. The order is always `BlockAction.allCases`.
        public var actions = Set(BlockAction.allCases)

        public static let spacingRange: ClosedRange<CGFloat> = 0...24
        public static let statusBarWidthRange: ClosedRange<CGFloat> = 1...6
        public static let opacityRange: ClosedRange<Double> = 0...1
        public static let failureTintOpacityRange: ClosedRange<Double> = 0...0.5
        public static let dividerThicknessRange: ClosedRange<CGFloat> = 1...4
        public static let statusBarGapRange: ClosedRange<CGFloat> = 0...12
        public static let statusBarInsetRange: ClosedRange<CGFloat> = 0...8
        public static let headerFontStepRange: ClosedRange<CGFloat> = 0...6
        public static let headerGapRange: ClosedRange<CGFloat> = 0...12
        public static let headerOpacityRange: ClosedRange<Double> = 0.1...1
        public static let runningRevealDelayRange: ClosedRange<Double> = 0...2
        public static let pinnedInsetRange: ClosedRange<CGFloat> = 0...16
        public static let foldedTabWidthRange: ClosedRange<CGFloat> = 20...80
        public static let foldedTabHeightRange: ClosedRange<CGFloat> = 12...40
        public static let foldedTabCornerRadiusRange: ClosedRange<CGFloat> = 0...12
        public static let foldedTabBorderWidthRange: ClosedRange<CGFloat> = 0...4
        public static let chevronWidthRange: ClosedRange<CGFloat> = 0.5...4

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
        /// The autosuggestion after the cursor: the text's colour at this opacity.
        public var suggestionOpacity: Double = 0.4
        /// The editor while a command runs and the keys go to the program: at this opacity.
        public var inactiveOpacity: Double = 0.45
        /// The most history matches Ctrl+R lists (the newest first).
        public var historyMenuMatches = 200
        /// The most completions Tab lists.
        public var completionLimit = 200
        /// Rows the list above the editor shows before it scrolls.
        public var menuRows = 8
        /// The most of the shell's history file that is read (its tail), in bytes: a long-lived file can be many megabytes.
        public var historyFileMaxBytes = 4_000_000
        /// `StopButton` shows while a command runs; off, it shows nothing.
        public var showStop = true

        // The context chips (`ContextChipsView`), in points unless noted. Ranges and notes: ViewLook.swift.
        /// Between one chip and the next.
        public var chipGap: CGFloat = 6
        /// Between a chip's icon and its text.
        public var chipIconGap: CGFloat = 4
        /// A chip's text is this many points under the terminal's font size (never under the least font size).
        public var chipFontStep: CGFloat = 2
        /// The text's weight; the default is how the chips were drawn (a `.weight(.semibold)` in the view never took effect).
        public var chipWeight: ChipWeight = .regular
        public var chipPaddingX: CGFloat = 6
        public var chipPaddingY: CGFloat = 3
        /// A chip's fill: the foreground at this opacity.
        public var chipBackgroundOpacity: Double = 0.04
        public var chipCornerRadius: CGFloat = 4
        /// A chip's hairline border: the foreground at this opacity.
        public var chipBorderOpacity: Double = 0.12
        /// A chip that says nothing happened (no changes) draws its text at this opacity.
        public var chipDimmedOpacity: Double = 0.55

        // The history and completions list (`InputMenuView`).
        /// A row is the font's own line plus this much.
        public var menuRowExtra: CGFloat = 8
        /// Between the rows and the footer line under them.
        public var menuRowGap: CGFloat = 4
        public var menuRowCornerRadius: CGFloat = 4
        /// Left and right of each row, of the footer and of the "no matches" line.
        public var menuPaddingX: CGFloat = 8
        /// Between a row's icon and its text.
        public var menuIconGap: CGFloat = 8
        public var menuIconWidth: CGFloat = 14
        public var menuIconOpacity: Double = 0.5
        /// An icon is this many points under the terminal's font size (never under the least font size).
        public var menuIconFontStep: CGFloat = 3
        /// A row that is not the chosen one: the text at this opacity.
        public var menuTextOpacity: Double = 0.75
        /// The "no matching commands" line.
        public var menuEmptyOpacity: Double = 0.45
        /// The keys line under the rows.
        public var menuFooterOpacity: Double = 0.4
        /// The footer is this many points under the terminal's font size (never under the least font size).
        public var menuFooterFontStep: CGFloat = 3

        /// The lines the native command line grows to before it scrolls.
        public var editorMaxLines = 8

        public static let historyMenuMatchesRange: ClosedRange<Int> = 10...1_000
        public static let completionLimitRange: ClosedRange<Int> = 10...1_000
        public static let menuRowsRange: ClosedRange<Int> = 3...20
        public static let historyFileMaxBytesRange: ClosedRange<Int> = 100_000...64_000_000
        public static let historySizeRange: ClosedRange<Int> = 0...100_000
        /// For `suggestionOpacity` and `inactiveOpacity`.
        public static let opacityRange: ClosedRange<Double> = 0.1...1

        public init() {}
    }

    /// The find bar over a pane (`FindBar`), in points unless noted. Ranges and notes: ViewLook.swift.
    public struct Find: Equatable, Codable, Sendable {
        /// What the bar is drawn on.
        public var material: FindMaterial = .regular
        /// Inside the bar, around its controls.
        public var padding: CGFloat = 6
        public var cornerRadius: CGFloat = 8
        /// Between the bar and the pane's edges.
        public var margin: CGFloat = 8
        /// Between the bar's controls.
        public var spacing: CGFloat = 6
        /// The search field is as wide as its room allows, between these two widths.
        public var fieldMinWidth: CGFloat = 120
        public var fieldMaxWidth: CGFloat = 240
        /// The count ("3 of 12") keeps at least this much room, so the bar does not jump while the count changes.
        public var countMinWidth: CGFloat = 56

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
        /// The visual bell: the foreground this strong over the pane, fading out over `bellFlashDuration` seconds.
        public var bellFlashOpacity: Double = 0.12
        public var bellFlashDuration: Double = 0.15
        /// Bells closer together than this many seconds are one (a program printing BEL in a loop beeps once).
        public var bellMinInterval: Double = 0.2
        /// Whether a program that asks for the mouse (vim with `mouse=a`, tmux, htop) gets it. Off, the mouse always selects and scrolls the terminal
        /// (holding Shift does that with it on).
        public var programsUseMouse = true
        /// How far the wheel and the trackpad scroll, as a multiple of the system's own amount: 1 is as before.
        public var scrollSpeed: Double = 1
        /// The Unicode scalars (code points) that end a word when a double click selects one.
        /// Space and tab always do, and are not part of the text; a scalar listed twice counts once; control characters are dropped; at most `wordSeparatorsMaxCount` scalars are kept.
        /// Empty means only blanks end a word.
        /// The default is the library's own rule.
        public var wordSeparators = WordSeparators.defaultText

        public static let scrollSpeedRange: ClosedRange<Double> = 0.25...4
        public static let wordSeparatorsMaxCount = WordSeparators.maxCount
        public static let scrollbackRange: ClosedRange<Int> = 100_000...1_000_000_000
        public static let bellFlashOpacityRange: ClosedRange<Double> = 0.02...0.5
        public static let bellFlashDurationRange: ClosedRange<Double> = 0.05...1
        public static let bellMinIntervalRange: ClosedRange<Double> = 0...2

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
        blocks.hover.color ?? appearance.theme.background.mixed(with: appearance.theme.foreground, by: blocks.hover.tint)
    }
    /// The search's colours as this configuration resolves them (its `searchMatchTint` over the theme's palette).
    public var searchColors: (match: RGB, current: RGB) { appearance.theme.searchColors(tint: appearance.searchMatchTint) }
    public var hoverBorderColor: RGB { hoverColor.darkened(by: blocks.hover.borderDarkening) }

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
        value.appearance.faintOpacity = clamp(appearance.faintOpacity, Appearance.faintOpacityRange)
        value.appearance.cursorThickness = clamp(appearance.cursorThickness, Appearance.cursorThicknessRange)
        value.appearance.unfocusedCursorStroke = clamp(appearance.unfocusedCursorStroke, Appearance.unfocusedCursorStrokeRange)
        value.appearance.underlineThickness = clamp(appearance.underlineThickness, Appearance.decorationThicknessRange)
        value.appearance.strikethroughThickness = clamp(appearance.strikethroughThickness, Appearance.decorationThicknessRange)
        value.appearance.searchMatchTint = clamp(appearance.searchMatchTint, Appearance.searchMatchTintRange)
        value.appearance.searchTextContrast = clamp(appearance.searchTextContrast, Appearance.searchTextContrastRange)
        value.blocks.hover.tint = clamp(blocks.hover.tint, BlockHover.tintRange)
        value.blocks.hover.borderDarkening = clamp(blocks.hover.borderDarkening, BlockHover.borderDarkeningRange)
        value.blocks.failureTintOpacity = clamp(blocks.failureTintOpacity, Blocks.failureTintOpacityRange)
        value.blocks.dividerThickness = clamp(blocks.dividerThickness, Blocks.dividerThicknessRange)
        value.blocks.statusBarGap = clamp(blocks.statusBarGap, Blocks.statusBarGapRange)
        value.blocks.statusBarInset = clamp(blocks.statusBarInset, Blocks.statusBarInsetRange)
        value.blocks.headerFontStep = clamp(blocks.headerFontStep, Blocks.headerFontStepRange)
        value.blocks.headerGap = clamp(blocks.headerGap, Blocks.headerGapRange)
        value.blocks.headerOpacity = clamp(blocks.headerOpacity, Blocks.headerOpacityRange)
        value.blocks.runningRevealDelay = clamp(blocks.runningRevealDelay, Blocks.runningRevealDelayRange)
        value.blocks.pinnedInset = clamp(blocks.pinnedInset, Blocks.pinnedInsetRange)
        value.blocks.foldedTabWidth = clamp(blocks.foldedTabWidth, Blocks.foldedTabWidthRange)
        value.blocks.foldedTabHeight = clamp(blocks.foldedTabHeight, Blocks.foldedTabHeightRange)
        value.blocks.foldedTabCornerRadius = clamp(blocks.foldedTabCornerRadius, Blocks.foldedTabCornerRadiusRange)
        value.blocks.foldedTabBorderWidth = clamp(blocks.foldedTabBorderWidth, Blocks.foldedTabBorderWidthRange)
        value.blocks.chevronWidth = clamp(blocks.chevronWidth, Blocks.chevronWidthRange)
        value.appearance.lineHeight = clamp(appearance.lineHeight, Appearance.lineHeightRange)
        value.behavior.scrollSpeed = clamp(behavior.scrollSpeed, Behavior.scrollSpeedRange)
        value.behavior.wordSeparators = WordSeparators.normalized(behavior.wordSeparators)
        value.input.historyMenuMatches = min(max(input.historyMenuMatches, Input.historyMenuMatchesRange.lowerBound), Input.historyMenuMatchesRange.upperBound)
        value.input.completionLimit = min(max(input.completionLimit, Input.completionLimitRange.lowerBound), Input.completionLimitRange.upperBound)
        value.input.menuRows = min(max(input.menuRows, Input.menuRowsRange.lowerBound), Input.menuRowsRange.upperBound)
        value.input.historyFileMaxBytes = min(max(input.historyFileMaxBytes, Input.historyFileMaxBytesRange.lowerBound), Input.historyFileMaxBytesRange.upperBound)
        value.input.suggestionOpacity = clamp(input.suggestionOpacity, Input.opacityRange)
        value.input.inactiveOpacity = clamp(input.inactiveOpacity, Input.opacityRange)
        validateViewLook(&value)
        value.behavior.bellFlashOpacity = clamp(behavior.bellFlashOpacity, Behavior.bellFlashOpacityRange)
        value.behavior.bellFlashDuration = clamp(behavior.bellFlashDuration, Behavior.bellFlashDurationRange)
        value.behavior.bellMinInterval = clamp(behavior.bellMinInterval, Behavior.bellMinIntervalRange)
        // Each chip once, in its first place.
        var seen = Set<ContextChip>()
        value.input.chips = input.chips.filter { seen.insert($0).inserted }
        value.input.historySize = min(max(input.historySize, Input.historySizeRange.lowerBound), Input.historySizeRange.upperBound)
        value.behavior.scrollbackBytes = min(max(behavior.scrollbackBytes, Behavior.scrollbackRange.lowerBound), Behavior.scrollbackRange.upperBound)
        return value
    }
}

func clamp<Value: BinaryFloatingPoint>(_ value: Value, _ range: ClosedRange<Value>) -> Value {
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

    /// The lowest share of this colour, laid over `surface` as ink, whose result reaches `ratio` of contrast with `surface`, searched in hundredths from
    /// `floor` and never above 1 (a colour that cannot reach it gets full ink).
    public func inkShare(on surface: RGB, reaching ratio: Double = 3, from floor: Double = 0.6) -> Double {
        for percent in Int((floor * 100).rounded())...100 {
            let share = Double(percent) / 100
            if surface.mixed(with: self, by: share).contrast(with: surface) >= ratio { return share }
        }
        return 1
    }

    /// WCAG contrast ratio with `other`, 1 to 21.
    public func contrast(with other: RGB) -> Double {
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
    /// The text inside a selection; nil keeps each character's own colour.
    public var selectionText: RGB?
    /// ANSI 0–15.
    public var palette: [RGB]
    /// The matches of a search; nil is the palette's yellow over the background.
    public var searchMatch: RGB?
    /// The match the search is on; nil is the palette's bright yellow.
    public var searchCurrent: RGB?

    public init(foreground: RGB, background: RGB, cursor: RGB? = nil, cursorText: RGB? = nil, bold: RGB? = nil,
                selection: RGB, selectionText: RGB? = nil, palette: [RGB], searchMatch: RGB? = nil, searchCurrent: RGB? = nil) {
        self.foreground = foreground; self.background = background; self.cursor = cursor
        self.cursorText = cursorText; self.bold = bold
        self.selection = selection; self.selectionText = selectionText; self.palette = palette
        self.searchMatch = searchMatch; self.searchCurrent = searchCurrent
    }

    /// The search's colours, resolved: the theme's own when it sets none, so a host can show what a theme that follows them gives.
    /// A match that is not set mixes the palette's yellow into the background by `tint`; this property uses `Appearance.searchMatchTint`'s default,
    /// and `TerminalConfiguration.searchColors` the configuration's.
    public func searchColors(tint: Double) -> (match: RGB, current: RGB) {
        (searchMatch ?? background.mixed(with: palette[3], by: tint), searchCurrent ?? palette[11])
    }

    public var searchColors: (match: RGB, current: RGB) { searchColors(tint: TerminalConfiguration.Appearance().searchMatchTint) }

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
    /// nil is the foreground at `tint` over the background.
    public var color: RGB?
    /// A hairline in a darker shade of the colour.
    public var border = false
    /// Inset from the pane's edges and the neighbouring blocks; above 0 the hover becomes a rounded card.
    public var margin: CGFloat = 0
    /// The card's corners, used when `margin` is above 0; never more than half its height.
    public var cornerRadius: CGFloat = 6
    /// The default fill: the foreground mixed this much into the background (and the least a custom colour keeps over a see-through pane).
    public var tint: Double = 0.05
    /// The border is the fill mixed this much toward black.
    public var borderDarkening: Double = 0.3

    public static let marginRange: ClosedRange<CGFloat> = 0...16
    public static let cornerRadiusRange: ClosedRange<CGFloat> = 0...16
    public static let tintRange: ClosedRange<Double> = 0...0.5
    public static let borderDarkeningRange: ClosedRange<Double> = 0...1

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
        case foreground, background, cursor, cursorText, bold, selection, selectionText, palette, searchMatch, searchCurrent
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
            selectionText: values.lenient(RGB.self, .selectionText),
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
    private enum CodingKeys: String, CodingKey { case style, appearance, blocks, input, find, behavior, shell }

    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        style = values.lenient(TerminalStyle.self, .style) ?? style
        appearance = values.lenient(Appearance.self, .appearance) ?? appearance
        blocks = values.lenient(Blocks.self, .blocks) ?? blocks
        input = values.lenient(Input.self, .input) ?? input
        find = values.lenient(Find.self, .find) ?? find
        behavior = values.lenient(Behavior.self, .behavior) ?? behavior
        shell = values.lenient(Shell.self, .shell) ?? shell
    }
}

extension TerminalConfiguration.Appearance {
    private enum CodingKeys: String, CodingKey {
        case theme, fontName, fontSize, ligatures, cursorShape, cursorBlink, cursorBlinkInterval, horizontalPadding, verticalPadding
        case backgroundOpacity, minimumContrast, fallbackFonts
        case thickenFont, faintOpacity, cursorThickness, unfocusedCursorStroke, underlineThickness, strikethroughThickness, searchMatchTint, searchTextContrast
        case lineHeight, boldAsBright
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
        thickenFont = values.lenient(Bool.self, .thickenFont) ?? thickenFont
        faintOpacity = values.lenient(Double.self, .faintOpacity) ?? faintOpacity
        cursorThickness = values.lenient(CGFloat.self, .cursorThickness) ?? cursorThickness
        unfocusedCursorStroke = values.lenient(CGFloat.self, .unfocusedCursorStroke) ?? unfocusedCursorStroke
        underlineThickness = values.lenient(CGFloat.self, .underlineThickness) ?? underlineThickness
        strikethroughThickness = values.lenient(CGFloat.self, .strikethroughThickness) ?? strikethroughThickness
        searchMatchTint = values.lenient(Double.self, .searchMatchTint) ?? searchMatchTint
        searchTextContrast = values.lenient(Double.self, .searchTextContrast) ?? searchTextContrast
        lineHeight = values.lenient(Double.self, .lineHeight) ?? lineHeight
        boldAsBright = values.lenient(Bool.self, .boldAsBright) ?? boldAsBright
    }
}

extension TerminalConfiguration.Blocks {
    private enum CodingKeys: String, CodingKey {
        case spacing, showDividers, dividerOpacity, statusBars, statusBarWidth, colors, hover, tintFailures, showDuration, pinCommand
        case failureTintOpacity, dividerThickness, statusBarGap, statusBarInset, headerFontStep, headerGap, headerOpacity, runningRevealDelay
        case pinnedInset, foldedTabWidth, foldedTabHeight, foldedTabCornerRadius, foldedTabBorderWidth, chevronWidth
        case showBar, actions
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
        failureTintOpacity = values.lenient(Double.self, .failureTintOpacity) ?? failureTintOpacity
        dividerThickness = values.lenient(CGFloat.self, .dividerThickness) ?? dividerThickness
        statusBarGap = values.lenient(CGFloat.self, .statusBarGap) ?? statusBarGap
        statusBarInset = values.lenient(CGFloat.self, .statusBarInset) ?? statusBarInset
        headerFontStep = values.lenient(CGFloat.self, .headerFontStep) ?? headerFontStep
        headerGap = values.lenient(CGFloat.self, .headerGap) ?? headerGap
        headerOpacity = values.lenient(Double.self, .headerOpacity) ?? headerOpacity
        runningRevealDelay = values.lenient(Double.self, .runningRevealDelay) ?? runningRevealDelay
        pinnedInset = values.lenient(CGFloat.self, .pinnedInset) ?? pinnedInset
        foldedTabWidth = values.lenient(CGFloat.self, .foldedTabWidth) ?? foldedTabWidth
        foldedTabHeight = values.lenient(CGFloat.self, .foldedTabHeight) ?? foldedTabHeight
        foldedTabCornerRadius = values.lenient(CGFloat.self, .foldedTabCornerRadius) ?? foldedTabCornerRadius
        foldedTabBorderWidth = values.lenient(CGFloat.self, .foldedTabBorderWidth) ?? foldedTabBorderWidth
        chevronWidth = values.lenient(CGFloat.self, .chevronWidth) ?? chevronWidth
        showBar = values.lenient(Bool.self, .showBar) ?? showBar
        // Read as names: an action this build does not know is skipped.
        if let names = values.lenient([String].self, .actions) {
            actions = Set(names.compactMap(BlockAction.init(rawValue:)))
        }
    }
}

extension TerminalConfiguration.Input {
    private enum CodingKeys: String, CodingKey {
        case chips, historySize, autosuggestions, completions, suggestionOpacity, inactiveOpacity
        case historyMenuMatches, completionLimit, menuRows, historyFileMaxBytes, showStop
        case chipGap, chipIconGap, chipFontStep, chipWeight, chipPaddingX, chipPaddingY, chipBackgroundOpacity, chipCornerRadius, chipBorderOpacity, chipDimmedOpacity
        case menuRowExtra, menuRowGap, menuRowCornerRadius, menuPaddingX, menuIconGap, menuIconWidth, menuIconOpacity, menuIconFontStep
        case menuTextOpacity, menuEmptyOpacity, menuFooterOpacity, menuFooterFontStep, editorMaxLines
    }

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
        suggestionOpacity = values.lenient(Double.self, .suggestionOpacity) ?? suggestionOpacity
        inactiveOpacity = values.lenient(Double.self, .inactiveOpacity) ?? inactiveOpacity
        historyMenuMatches = values.lenient(Int.self, .historyMenuMatches) ?? historyMenuMatches
        completionLimit = values.lenient(Int.self, .completionLimit) ?? completionLimit
        menuRows = values.lenient(Int.self, .menuRows) ?? menuRows
        historyFileMaxBytes = values.lenient(Int.self, .historyFileMaxBytes) ?? historyFileMaxBytes
        showStop = values.lenient(Bool.self, .showStop) ?? showStop
        chipGap = values.lenient(CGFloat.self, .chipGap) ?? chipGap
        chipIconGap = values.lenient(CGFloat.self, .chipIconGap) ?? chipIconGap
        chipFontStep = values.lenient(CGFloat.self, .chipFontStep) ?? chipFontStep
        chipWeight = values.lenient(ChipWeight.self, .chipWeight) ?? chipWeight
        chipPaddingX = values.lenient(CGFloat.self, .chipPaddingX) ?? chipPaddingX
        chipPaddingY = values.lenient(CGFloat.self, .chipPaddingY) ?? chipPaddingY
        chipBackgroundOpacity = values.lenient(Double.self, .chipBackgroundOpacity) ?? chipBackgroundOpacity
        chipCornerRadius = values.lenient(CGFloat.self, .chipCornerRadius) ?? chipCornerRadius
        chipBorderOpacity = values.lenient(Double.self, .chipBorderOpacity) ?? chipBorderOpacity
        chipDimmedOpacity = values.lenient(Double.self, .chipDimmedOpacity) ?? chipDimmedOpacity
        menuRowExtra = values.lenient(CGFloat.self, .menuRowExtra) ?? menuRowExtra
        menuRowGap = values.lenient(CGFloat.self, .menuRowGap) ?? menuRowGap
        menuRowCornerRadius = values.lenient(CGFloat.self, .menuRowCornerRadius) ?? menuRowCornerRadius
        menuPaddingX = values.lenient(CGFloat.self, .menuPaddingX) ?? menuPaddingX
        menuIconGap = values.lenient(CGFloat.self, .menuIconGap) ?? menuIconGap
        menuIconWidth = values.lenient(CGFloat.self, .menuIconWidth) ?? menuIconWidth
        menuIconOpacity = values.lenient(Double.self, .menuIconOpacity) ?? menuIconOpacity
        menuIconFontStep = values.lenient(CGFloat.self, .menuIconFontStep) ?? menuIconFontStep
        menuTextOpacity = values.lenient(Double.self, .menuTextOpacity) ?? menuTextOpacity
        menuEmptyOpacity = values.lenient(Double.self, .menuEmptyOpacity) ?? menuEmptyOpacity
        menuFooterOpacity = values.lenient(Double.self, .menuFooterOpacity) ?? menuFooterOpacity
        menuFooterFontStep = values.lenient(CGFloat.self, .menuFooterFontStep) ?? menuFooterFontStep
        editorMaxLines = values.lenient(Int.self, .editorMaxLines) ?? editorMaxLines
    }
}

extension TerminalConfiguration.Find {
    private enum CodingKeys: String, CodingKey { case material, padding, cornerRadius, margin, spacing, fieldMinWidth, fieldMaxWidth, countMinWidth }

    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        material = values.lenient(FindMaterial.self, .material) ?? material
        padding = values.lenient(CGFloat.self, .padding) ?? padding
        cornerRadius = values.lenient(CGFloat.self, .cornerRadius) ?? cornerRadius
        margin = values.lenient(CGFloat.self, .margin) ?? margin
        spacing = values.lenient(CGFloat.self, .spacing) ?? spacing
        fieldMinWidth = values.lenient(CGFloat.self, .fieldMinWidth) ?? fieldMinWidth
        fieldMaxWidth = values.lenient(CGFloat.self, .fieldMaxWidth) ?? fieldMaxWidth
        countMinWidth = values.lenient(CGFloat.self, .countMinWidth) ?? countMinWidth
    }
}

extension TerminalConfiguration.Behavior {
    private enum CodingKeys: String, CodingKey {
        case scrollbackBytes, optionAsAlt, copyOnSelect, clipboardWrite, secureKeyboardEntry, confirmUnsafePaste, bell
        case bellFlashOpacity, bellFlashDuration, bellMinInterval, programsUseMouse, scrollSpeed, wordSeparators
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
        bellFlashOpacity = values.lenient(Double.self, .bellFlashOpacity) ?? bellFlashOpacity
        bellFlashDuration = values.lenient(Double.self, .bellFlashDuration) ?? bellFlashDuration
        bellMinInterval = values.lenient(Double.self, .bellMinInterval) ?? bellMinInterval
        programsUseMouse = values.lenient(Bool.self, .programsUseMouse) ?? programsUseMouse
        scrollSpeed = values.lenient(Double.self, .scrollSpeed) ?? scrollSpeed
        wordSeparators = values.lenient(String.self, .wordSeparators) ?? wordSeparators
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
    private enum CodingKeys: String, CodingKey { case color, border, margin, cornerRadius, tint, borderDarkening }

    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        color = values.lenient(RGB.self, .color)
        border = values.lenient(Bool.self, .border) ?? border
        margin = values.lenient(CGFloat.self, .margin) ?? margin
        cornerRadius = values.lenient(CGFloat.self, .cornerRadius) ?? cornerRadius
        tint = values.lenient(Double.self, .tint) ?? tint
        borderDarkening = values.lenient(Double.self, .borderDarkening) ?? borderDarkening
    }
}
