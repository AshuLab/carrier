import CarrierCore
import CarrierUI
import SwiftUI

/// The explorer's place in the window's detail, to the right of the conversation: the edge that resizes it and, when it fills the window, the panel drawn over the conversation,
/// which keeps the width it had so nothing of it is laid out again (docs/macos/files.md).
struct FileExplorerSlot: View {
    let model: FileExplorerModel
    /// The width of the detail, which the panel shares with the conversation.
    let detailWidth: CGFloat
    let layout: LayoutMetrics
    /// Where the window's buttons end when the panel, filled, is drawn at the window's left edge (the sidebar hidden): the panel's header starts after them. Nil leaves the usual inset.
    var windowButtonsInset: CGFloat?
    let close: () -> Void
    /// The width the drag began at, and the one it is at; the defaults are written once per drag.
    @State private var began: CGFloat?
    @State private var dragged: CGFloat?

    private func width(wanted: Double? = nil, filled: Bool = false) -> CGFloat {
        explorerWidth(detail: detailWidth, fileOpen: model.openFile != nil, wanted: wanted, filled: filled)
    }

    /// The room the panel takes beside the conversation.
    private var beside: CGFloat { dragged ?? width(wanted: model.width) }

    var body: some View {
        let drawn = model.isFilled ? width(filled: true) : beside
        HStack(spacing: Tokens.Space.none) {
            handle.accessibilityHidden(model.isFilled)
            // a panel wider than its room is drawn over the conversation, to the left of it
            FileExplorerPanel(model: model, narrow: explorerIsNarrow(drawn), width: drawn, leadingInset: model.isFilled ? windowButtonsInset ?? Tokens.Space.s14 : Tokens.Space.s14, close: close)
                .frame(width: drawn)
                .panelCard(layout)
                .frame(width: beside, alignment: .trailing)
        }
    }

    private var handle: some View {
        TerminalResizeHandle(
            horizontal: true,
            thickness: layout.gap,
            accessibilityLabel: Copy.explorerResize(),
            accessibilityValue: Copy.terminalPointsValue(count: Int(beside.rounded())),
            onDragChanged: { deltaX in
                let start = began ?? beside
                began = start
                // the panel grows as the edge goes left
                dragged = width(wanted: Double(start - deltaX))
            },
            onDragEnded: {
                if let dragged { model.width = Double(dragged) }
                dragged = nil
                began = nil
            },
            onAdjust: { increment in
                let from = beside
                (dragged, began) = (nil, nil)
                model.width = Double(width(wanted: Double(from + (increment ? 24 : -24))))
            }
        )
    }
}
