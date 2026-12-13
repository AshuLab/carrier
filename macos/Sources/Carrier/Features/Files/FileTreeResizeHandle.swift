import CarrierCore
import CarrierUI
import SwiftUI

/// The edge between the tree and the preview, which the person drags to give one more room and the other less (`explorerTreeWidth` keeps both usable). It draws the same thin
/// line the panel had there, over a wider place to grab; the width is kept with the session's explorer (`FileExplorerModel.treeWidth`), and the keyboard moves it too.
struct FileTreeResizeHandle: View {
    let model: FileExplorerModel
    /// The panel's width, which the tree shares with the preview.
    let panel: CGFloat
    /// What the tree is drawn at while it is dragged: the defaults are written once per drag, not per frame.
    @Binding var dragged: CGFloat?
    @State private var began: CGFloat?

    /// The width the tree has now.
    var current: CGFloat { dragged ?? explorerTreeWidth(panel: panel, wanted: model.treeWidth) }

    var body: some View {
        TerminalResizeHandle(
            horizontal: true,
            thickness: Tokens.Space.s6,
            accessibilityLabel: Copy.explorerTreeResize(),
            accessibilityValue: Copy.terminalPointsValue(count: Int(current.rounded())),
            onDragChanged: { deltaX in
                let start = began ?? current
                began = start
                // the tree grows as the edge goes right
                dragged = explorerTreeWidth(panel: panel, wanted: Double(start + deltaX))
            },
            onDragEnded: {
                if let dragged { model.treeWidth = Double(dragged) }
                dragged = nil
                began = nil
            },
            onAdjust: { increment in
                let from = current
                (dragged, began) = (nil, nil)
                model.treeWidth = Double(explorerTreeWidth(panel: panel, wanted: Double(from + (increment ? 24 : -24))))
            }
        )
        .overlay { SettingsDivider(vertical: true) }
    }
}
