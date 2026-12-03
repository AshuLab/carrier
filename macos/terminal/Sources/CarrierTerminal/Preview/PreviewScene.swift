import CoreGraphics

/// What a `TerminalPreview` draws: one scene per kind of Settings screen, each a static fake transcript (program output, so it stays English).
/// `docs/api.md` says what each holds.
public enum PreviewScene: String, CaseIterable, Sendable {
    /// The Carrier style: a block or two over the command line, with chips and an autosuggestion.
    case carrierStyle
    /// The Classic style: the shell's own prompt in a plain grid.
    case classicStyle
    /// Foreground, bold, selection, search matches, the cursor and the 16 ANSI colours as 8 by 2.
    case colors
    /// Bold, faint, underline, strikethrough, italic, ligature pairs, icon glyphs, CJK and box drawing.
    case text
    /// A prompt line with the cursor, and the same cursor magnified.
    case cursor
    /// Four blocks: one that succeeded, one that failed, one running and a long one with its pinned command and its fold tab.
    case blocks
    /// The command line, mode line: output, chips, a multi-line editor with its autosuggestion, and Stop.
    case commandLine
    /// The command line, mode lists: the history list or the completion list over a one-line editor.
    case lists
    /// The command line, mode search: a pane with highlighted matches and the find bar.
    case search

    /// The height it is drawn at, in points: fixed, so changing a value never moves what is around it.
    public var height: CGFloat {
        switch self {
        case .carrierStyle: 216
        case .classicStyle: 160
        case .colors: 168
        case .text: 188
        case .cursor: 112
        case .blocks: 272
        case .commandLine: 172
        case .lists: 240
        case .search: 160
        }
    }

    /// The pane's width in points: 640, or as wide as the room the host has (`simulation.roomWidth`) when that is wider; the search follows `simulation.paneWidth` instead.
    public func width(_ simulation: PreviewSimulation) -> CGFloat {
        self == .search ? min(max(simulation.paneWidth, PreviewSimulation.paneWidthRange.lowerBound), PreviewSimulation.paneWidthRange.upperBound) : max(640, simulation.roomWidth)
    }

    /// The style the scene is drawn in: the two style scenes, the blocks and the command line are the Carrier style's, the rest are plain grids.
    var style: TerminalStyle {
        switch self {
        case .carrierStyle, .blocks, .commandLine, .lists: .carrier
        case .classicStyle, .colors, .text, .cursor, .search: .classic
        }
    }
}

/// Which list the lists scene draws.
public enum PreviewList: String, CaseIterable, Sendable {
    /// Ctrl+R: the commands that were run, the newest next to the editor.
    case history
    /// Tab: what can complete the word.
    case completion
}

/// The states a preview can be put in, one value for all of them: each reaches the drawing and the layout.
public struct PreviewSimulation: Equatable, Sendable {
    /// The pointer is over a block: its hover and the bar of its controls (blocks).
    public var pointerOverBlock = false
    /// A command is running: the chips dimmed, the editor inactive, Stop shown (command line).
    public var runningCommand = false
    /// The list has no rows, so it shows its empty message (lists).
    public var emptyList = false
    /// The pane does not have the keys, so its cursor is the hollow one (cursor).
    public var windowWithoutFocus = false
    /// Which list the lists scene draws.
    public var list = PreviewList.history
    /// The pane's width in points, for the find bar (search).
    public var paneWidth: CGFloat = Self.paneWidthRange.upperBound

    /// The width the host has for the picture, in points: a scene wider than its 640 is drawn that wide (its blocks, lines and fill reach the edge), and one in less room is drawn
    /// at 640 and scaled down by `TerminalPreview.size`. The search keeps `paneWidth`.
    public var roomWidth: CGFloat = 0

    public static let paneWidthRange: ClosedRange<CGFloat> = 280...640

    public init() {}
}
