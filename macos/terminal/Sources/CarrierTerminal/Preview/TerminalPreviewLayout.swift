import CoreGraphics
import Foundation

/// What a preview holds for a configuration and a simulation, as a plain value: the tests read it, so no window is needed.
/// It is made from the same pieces the view draws from (the engine's blocks and rows, `PaneLayout`'s frames, the chips, the list and the find bar's own rules).
public struct TerminalPreviewLayout: Equatable, Sendable {
    /// One command block on screen, top to bottom.
    public struct Block: Equatable, Sendable {
        public enum State: Equatable, Sendable { case succeeded, failed(exitCode: Int32), running }
        public var command: String
        /// The context line over the command (carrier style); empty in the classic one.
        public var header: String
        public var state: State
        public var duration: TimeInterval?
        /// The block's output rows as text.
        public var output: [String]
        /// `blocks.statusBars` gives it a bar at its left edge.
        public var hasStatusBar: Bool
        public var hasDivider: Bool
        /// A failed block with `blocks.tintFailures`.
        public var isTinted: Bool
        /// The block whose header scrolled away, held at the top as the pinned command (`blocks.pinCommand`).
        public var isPinned: Bool
        /// The block's top and bottom edges in the pane, in points; the part scrolled away is above 0.
        public var top: CGFloat
        public var bottom: CGFloat
    }

    /// The block under the pointer (`simulation.pointerOverBlock`) and what its bar offers.
    public struct Hover: Equatable, Sendable {
        public var command: String
        /// The actions its bar offers, in the bar's order: none while `blocks.showBar` is off or in the classic style.
        public var bar: [BlockAction]
        /// The hover's card, in the pane's points.
        public var rect: CGRect
    }

    /// The command line's editor.
    public struct Editor: Equatable, Sendable {
        /// The lines it shows: the last ones, up to `input.editorMaxLines`.
        public var lines: [String]
        /// What follows the cursor, dimmed; nil with `input.autosuggestions` off.
        public var suggestion: String?
        /// A command is running and the keys go to it: the editor is drawn at `input.inactiveOpacity`.
        public var isInactive: Bool
        /// Stop is shown (`input.showStop` while a command runs).
        public var showsStop: Bool
    }

    /// The history or the completion list.
    public struct List: Equatable, Sendable {
        public var kind: PreviewList
        /// The rows drawn: as many as `input.menuRows` asks for, the items there are (up to the list's limit) and the fixed height has room for.
        public var rows: [String]
        /// How many items the list has before the rows are cut (`input.historyMenuMatches` or `input.completionLimit`).
        public var total: Int
        /// How many rows the fixed height has room for.
        public var fitting: Int
        /// What the list says in place of its rows when it has none.
        public var message: String?
    }

    /// The find bar over the pane.
    public struct Find: Equatable, Sendable {
        /// The search field's width: its room at this pane width, between `find.fieldMinWidth` and `find.fieldMaxWidth`.
        public var fieldWidth: CGFloat
        /// The whole bar, margins excluded.
        public var width: CGFloat
        /// The bar is wider than the pane (a narrow pane): the field is at its least and the bar is cut.
        public var overflows: Bool
        public var count: String
        /// The matches highlighted in the pane's rows.
        public var matches: Int
    }

    public var scene: PreviewScene
    /// The size it is drawn at, in points.
    public var size: CGSize
    /// One cell of the grid, in points.
    public var cell: CGSize
    /// The grid's rows as text, from the first to the last that has anything on it.
    public var rows: [String]
    /// The coloured cells of each row that has any, left to right: the strip of the 16 ANSI colours is two rows of eight.
    public var swatches: [[RGB]]
    public var blocks: [Block]
    public var hover: Hover?
    /// The pinned command's fold tab (`blocks.foldedTab…`), nil with `blocks.pinCommand` off.
    public var foldTab: CGSize?
    /// The context chips over the command line, in order.
    public var chips: [String]
    public var editor: Editor?
    public var list: List?
    public var find: Find?
    /// A backdrop is behind the pane, which is drawn at `appearance.backgroundOpacity`.
    public var hasBackdrop: Bool
    /// The pane draws the hollow cursor of a pane without the keys.
    public var cursorIsHollow: Bool
    /// The same cursor is drawn again, magnified, beside the pane.
    public var hasMagnifiedCursor: Bool
}
