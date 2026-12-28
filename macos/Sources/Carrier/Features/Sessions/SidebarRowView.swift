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
    @Environment(\.pieceTheme) private var theme
    @AppStorage(Preference.appearanceDensity) private var density
    /// Four segments of 13 points.
    private static let barWidth: CGFloat = 61
    /// Blue and not the accent: an orange accent would read as the step an epic stopped at.
    private static let underWay = Color.blue

    private var stuck: Color { row.attention == .error ? .red : SessionRowView.attention }
    private var ageStyle: AnyShapeStyle {
        row.attention != nil ? AnyShapeStyle(stuck) : row.state == .ready ? AnyShapeStyle(Color.green) : AnyShapeStyle(.tertiary)
    }

    var body: some View {
        HStack(alignment: .top, spacing: SidebarMetrics.inset) {
            ProjectIcon(repo: row.repo, name: row.name, colorKey: projectColorKey(row.repo), working: row.state == .running && off == false)
            VStack(alignment: .leading, spacing: SidebarMetrics.lineGap) {
                HStack(spacing: Tokens.Space.s6) {
                    Text(row.title ?? row.name).sidebarFont(.item).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(row.age).sidebarFont(.detail).monospacedDigit().foregroundStyle(ageStyle).lineLimit(1).fixedSize()
                }
                HStack(spacing: Tokens.Space.s4) {
                    if row.single { Glyph(.sparkles, size: 11).foregroundStyle(theme.accent) }
                    Text(row.subtitle).sidebarFont(.detail).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
                }
                if row.bar != nil || row.detail.isEmpty == false {
                    HStack(spacing: Tokens.Space.s6) {
                        if let bar = row.bar {
                            SegmentedProgress(done: bar.done, total: SidebarBar.stages, current: bar.stopped ? stuck : bar.current ? Self.underWay : nil, height: 4)
                                .frame(width: Self.barWidth)
                        }
                        Text(row.detail).sidebarFont(.detail).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
                        Spacer(minLength: 0)
                        ForEach(row.providers, id: \.self) { ProviderMark(name: $0, size: 12).foregroundStyle(.secondary) }
                    }
                }
            }
        }
        .padding(.horizontal, density.rowPadding).padding(.vertical, density.rowPadding)
        .opacity(off ? 0.55 : 1)
        .hoverCard { EpicCardView(card: row.card) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.spoken())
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
