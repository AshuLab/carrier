import CoreGraphics
import Foundation

/// The values that are not settings, in one place; docs/layout.md lists the visual ones.
/// Moving one into `TerminalConfiguration` means a field there and replacing its use here.
enum FixedStyle {
    /// The default hover: the foreground mixed this much into the background.
    static let hoverTint = 0.05
    /// How much of the palette's yellow a search match mixes into the background.
    static let searchMatchTint = 0.35
    /// The least contrast text keeps over a search highlight (WCAG ratio).
    static let searchTextContrast = 4.5
    /// A program may hold the screen (synchronized output) at most this long before it is drawn anyway.
    static let renderHoldTimeout: TimeInterval = 1
    /// ⌘K waits at most this long for the shell to redraw its prompt before the history goes.
    static let redrawWait: TimeInterval = 0.5
    /// A command from the native editor waits at most this long for the shell's line editor to read keys, checking
    /// every `lineEditorPoll`.
    static let lineEditorWait: TimeInterval = 1
    static let lineEditorPoll: TimeInterval = 0.02
    /// The work one search step does before the window gets the main thread back.
    static let searchStep: TimeInterval = 0.004
    /// While a selection is dragged past the pane's edge, it scrolls every this often, a row more per row of distance.
    static let autoscrollInterval: TimeInterval = 0.05
    static let autoscrollMaxRows = 8
    /// How much of what a program wants to copy the question shows: characters, then lines.
    static let clipboardPreviewLength = 300
    static let clipboardPreviewLines = 6
    /// Bells closer together than this are one (a program printing BEL in a loop beeps once).
    static let bellMinInterval: TimeInterval = 0.2
    /// The visual bell: the foreground this strong over the pane, fading out over this long.
    static let bellFlashOpacity = 0.12
    static let bellFlashDuration: TimeInterval = 0.15
    /// The overlay scrollbar fades this long after the view stops moving.
    static let scrollerFadeDelay: TimeInterval = 1
    /// The hover's border: this much darker than its fill.
    static let hoverBorderDarkening = 0.3
    /// Between the status bar and the first column of text, in points.
    static let statusBarGap: CGFloat = 3
    /// Faint text (SGR 2): its colour at this opacity.
    static let faintOpacity: CGFloat = 0.5
    /// The bar and underline cursor shapes, in points.
    static let cursorThickness: CGFloat = 2
    /// The native editor while a command runs and keys go to the program.
    static let inactiveEditorOpacity: CGFloat = 0.45
    /// The block header line (context, duration): this many points under the terminal's font size.
    static let headerFontStep: CGFloat = 2
    /// Between the header line and the command, in points.
    static let headerGap: CGFloat = 3
    /// The header line's text: the foreground at this opacity.
    static let headerOpacity: CGFloat = 0.5
    /// A failed block's background: its `failed` colour at this opacity.
    static let failureTintOpacity: CGFloat = 0.08
    /// A command shows as running (its bar, its cursor row, the input panel's running state) only after this long:
    /// one that ends sooner (cd, ls) never flickers through a running state.
    static let runningRevealDelay: TimeInterval = 0.25
    /// The pinned command bar: room above and below its text, and the folded tab.
    static let pinnedInset: CGFloat = 6
    static let pinnedFoldedTab = CGSize(width: 30, height: 16)
    /// The most of the shell's history file read (its tail): a long-lived file can be many megabytes.
    static let historyFileMaxBytes = 4_000_000
    /// The list above the editor: the most history matches (Ctrl+R) and completions (Tab) listed, and how many rows
    /// show before it scrolls.
    static let historyMenuMatches = 200
    static let completionLimit = 200
    static let menuRows = 8
    /// The autosuggestion after the cursor.
    static let suggestionOpacity: CGFloat = 0.4
    /// Empty prompts remembered so their rows stay hidden; older ones have long scrolled away.
    static let emptyPromptsKept = 500
}
