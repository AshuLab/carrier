import CoreGraphics
import Foundation

/// The values that are not settings, in one place; docs/layout.md lists each with the reason it stays.
/// What changes how the pane looks is a setting of `TerminalConfiguration`; what is left is a timing the system or the
/// pipeline owns, a size of the interface that is not a design choice, or the amount a toggle means.
enum FixedStyle {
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
    /// The overlay scrollbar fades this long after the view stops moving.
    static let scrollerFadeDelay: TimeInterval = 1
    /// The stroke "Thicken font" adds along each glyph's outline, as a share of the font size (`kCTStrokeWidthAttributeName`).
    static let thickenStroke = 3.0
    /// The most of the shell's history file read (its tail): a long-lived file can be many megabytes.
    static let historyFileMaxBytes = 4_000_000
    /// The list above the editor: the most history matches (Ctrl+R) and completions (Tab) listed, and how many rows
    /// show before it scrolls.
    static let historyMenuMatches = 200
    static let completionLimit = 200
    static let menuRows = 8
    /// Empty prompts remembered so their rows stay hidden; older ones have long scrolled away.
    static let emptyPromptsKept = 500
}
