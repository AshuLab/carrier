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
    /// Empty prompts remembered so their rows stay hidden; older ones have long scrolled away.
    static let emptyPromptsKept = 500
    /// The block bar's buttons: each is this square, which is the bar's least height; the glyph inside is `blockBarGlyph` points.
    static let blockBarButtonSide: CGFloat = 24
    static let blockBarGlyph: CGFloat = 13
    /// The fade under the bar's first button, so a long header goes out softly instead of being cut.
    static let blockBarFade: CGFloat = 16
    /// A button's corner radius and its fill under the pointer and while pressed, as a share of the pane's text colour.
    static let blockBarButtonRadius: CGFloat = 6
    static let blockBarHoverFill = 0.10
    static let blockBarPressedFill = 0.20
    /// The bar's glyphs under the pointer and when disabled, as a share of the pane's text colour; at rest they take `RGB.inkShare`: the least that is 3:1
    /// against the surface under them (WCAG's for a control), and never under 0.6. Hovered is never fainter than rest.
    static let blockBarHoverInk = 0.95
    static let blockBarDisabledInk = 0.3
    /// The Stop button's text colour (a share of the pane's) and its least size (its font size is `StopButton.fontSize`).
    static let stopInk = 0.75
    static let stopMinWidth: CGFloat = 26
    static let stopMinHeight: CGFloat = 26
    static let stopPadding: CGFloat = 10
    /// What the find bar's system controls take besides the field and the count: the previous and next group and Done, at the small control size.
    /// Only a preview reads it, to say how wide the bar is at a pane width (`Find.barWidths`); the bar itself lets the system size them.
    static let findControlsWidth: CGFloat = 104
}
