import CarrierCore
import CarrierUI
import SwiftUI

extension View {
    /// An epic or a session under a section: the fill is drawn here, like the section rows', so it keeps the list's margin and does not
    /// reach the edges as the list's own highlight does.
    func selectableSidebarRow(selected: Bool, action: @escaping () -> Void) -> some View {
        modifier(SelectableSidebarRow(selected: selected, action: action))
    }

}

struct SidebarRowView: View {
    let row: SidebarRow
    /// Fleet is stopped: the row is what was kept, dimmed and still.
    var off = false
    @AppStorage(Preference.appearanceDensity) private var density
    private static let titleLine: CGFloat = 17, detailLine: CGFloat = 15

    private var detailColor: Color {
        guard row.state == .needsYou else { return .secondary }
        return row.attention == .error ? .red : SessionRowView.attention
    }

    var body: some View {
        HStack(spacing: SidebarMetrics.inset) {
            ProjectIcon(repo: row.repo, name: row.name, colorKey: projectColorKey(row.repo), working: row.state == .running && off == false)
            VStack(alignment: .leading, spacing: SidebarMetrics.lineGap) {
                // two lines before the ellipsis: a title is a sentence, and the number no longer takes room from it
                Text(row.title ?? row.name).sidebarFont(.item).lineLimit(2)
                Text("#\(row.issue) · \(row.detail)").sidebarFont(.detail).monospacedDigit().foregroundStyle(detailColor)
                    .lineLimit(1).truncationMode(.tail).frame(height: Self.detailLine, alignment: .leading)
            }
            Spacer(minLength: 4)
            Text(row.age).sidebarFont(.detail).monospacedDigit().foregroundStyle(.tertiary).lineLimit(1)
                .frame(height: Self.titleLine).frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, density.rowPadding).padding(.vertical, density.rowPadding)
        .opacity(off ? 0.55 : 1)
        .hoverCard { EpicCardView(card: row.card) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(([row.title ?? row.name, row.state.label(), row.detail] + (row.age.isEmpty ? [] : [row.age])).joined(separator: ", "))
    }
}

private struct SelectableSidebarRow: ViewModifier {
    @Environment(\.pieceTheme) private var theme
    let selected: Bool
    let action: () -> Void
    @State private var hovered = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.rowSelectionTint) private var group
    @Environment(\.listMoving) private var moving

    func body(content: Content) -> some View {
        let dark = scheme == .dark
        // while the list slides under the pointer no row is lit: each would flash as the rows pass under it
        let lit = hovered && moving == false
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(selected ? theme.selectedRow(dark: dark, group: group) : Color.primary.opacity(lit ? (dark ? 0.07 : 0.05) : 0)))
            .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.control))
            .environment(\.rowActive, selected || lit)
            .environment(\.rowState, selected ? .selected : lit ? .hovered : .resting)
            .onTapGesture(perform: action)
            .onHover { hovered = $0 }
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, action)
    }
}
