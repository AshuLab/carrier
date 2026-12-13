import CarrierCore
import CarrierUI
import SwiftUI

/// The toggle beside the filter by name: on, the tree lists only the files changed since the session began, with how many they are (docs/macos/files.md). It is a button that stays pressed,
/// not a choice of two, so it takes no more room than the field beside it can spare.
struct FileChangedToggle: View {
    let model: FileExplorerModel

    private var name: String { model.changes.map { Copy.explorerChangedCount(count: $0.total) } ?? Copy.explorerChanged() }

    var body: some View {
        Button { model.changedOnly.toggle() } label: {
            HStack(spacing: Tokens.Space.s4) {
                Glyph(.filter, size: 13).accessibilityHidden(true)
                if let total = model.changes?.total { Text(total, format: .number).scaledFont(12).monospacedDigit() }
            }
            .foregroundStyle(model.changedOnly ? .primary : .secondary)
            .padding(.horizontal, Tokens.Space.s6).frame(minWidth: IconButton.side, minHeight: IconButton.side).contentShape(Rectangle())
        }
        .buttonStyle(HoverFillButtonStyle(open: model.changedOnly, radius: Tokens.Radius.small))
        // the name filter looks through all the files
        .disabled(model.filter.isActive)
        // pressed, what a click does is to show all the files
        .tooltip(model.changedOnly ? Copy.explorerAllFiles() : name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(model.changedOnly ? .isSelected : [])
    }
}
