import CarrierCore
import CarrierUI
import SwiftUI

// The pieces of the one panel that chooses a model, used by the message box (`ComposerMenuButton`) and by a role or a start
// (`ModelPickerButton`): the accounts as tabs, the models one line each, and a row of segments per option.

/// The least the panel is wide; it grows when a row of segments needs more to say its words whole (a longer language, a larger text size).
let modelPanelMinWidth: CGFloat = 360
/// And the most: past it a word is made smaller, then cut (a provider's own long name for a mode).
private let modelPanelMaxWidth: CGFloat = 480

/// As wide as its content ideally is, between the least and the most. Only the segments should decide it: whatever has long text takes `keepsPanelWidth`.
private struct PanelWidth: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = min(max(modelPanelMinWidth, subviews.first?.sizeThatFits(.unspecified).width ?? 0), modelPanelMaxWidth)
        return subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: proposal.height)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

extension View {
    func modelPanelWidth() -> some View { PanelWidth { self } }
    /// Cuts or wraps its text at the panel's width instead of widening the panel.
    func keepsPanelWidth() -> some View { frame(idealWidth: modelPanelMinWidth) }
}
/// The same height whatever is chosen, so the panel does not move as the person goes through providers and models: the list takes what the
/// options leave, and each access option after the first adds its own row.
func modelPanelHeight(accessScales: Int) -> CGFloat { 360 + 70 * CGFloat(max(accessScales - 1, 0)) }
/// A list longer than this has a search above it.
let modelSearchThreshold = 5

/// A provider the panel offers as a tab.
struct ProviderTab: Identifiable {
    let name: String
    /// What the icon is looked up by (the harness): two agents of one provider share its mark.
    let icon: String
    var available = true
    /// Why it is off or faint, said on hover.
    var note: String?
    /// Faint but still reachable: a role's account that is not signed in.
    var faint = false
    var id: String { name }
}

/// The accounts, each its mark; the one shown says its name too. A dot marks the one a role has now.
struct AccountTabs: View {
    @Environment(\.pieceTheme) private var theme
    let tabs: [ProviderTab]
    let shown: String?
    var marked: String?
    /// The provider cannot change now: the other tabs are off.
    var locked = false
    let select: (String) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row
            ScrollView(.horizontal, showsIndicators: false) { row }
        }
        .padding(Tokens.Space.s5)
        .overlay(alignment: .bottom) { Divider() }
        .keepsPanelWidth()
    }

    private var row: some View {
        HStack(spacing: Tokens.Space.s2) {
            ForEach(tabs) { tab in
                let on = tab.name == shown
                let enabled = tab.available && (locked == false || on)
                Button { select(tab.name) } label: {
                    HStack(spacing: Tokens.Space.s5) {
                        AccountMark(account: tab.name, icon: tab.icon, size: 16)
                        if on { Text(ProviderIdentityStore.shared.shortName(of: tab.name)).scaledFont(11.5, weight: .semibold).lineLimit(1).fixedSize() }
                    }
                    .padding(.horizontal, Tokens.Space.s10).frame(maxWidth: .infinity, minHeight: 28)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(on ? theme.accent.opacity(0.24) : .clear))
                    .overlay(alignment: .topTrailing) {
                        if tab.name == marked { Circle().fill(.tint).frame(width: 5, height: 5).padding(Tokens.Space.s3) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(enabled == false).opacity(enabled ? (tab.faint ? 0.4 : 1) : 0.3)
                .help(tab.note.map { "\(tab.name) (\($0))" } ?? tab.name).accessibilityLabel(tab.name)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// A model in one line: a tick when chosen, its name, and what it is at the right, cut when long (whole on hover).
struct ModelRow: View {
    @Environment(\.pieceTheme) private var theme
    let title: String
    var hint: String?
    let ticked: Bool
    let action: () -> Void

    var body: some View {
        HoverRow(action: action, fill: ticked ? theme.accent.opacity(0.18) : nil) { _ in
            HStack(spacing: Tokens.Space.s8) {
                Glyph(.check, size: 10, bold: true).foregroundStyle(.tint).frame(width: 12).opacity(ticked ? 1 : 0)
                Text(title).scaledFont(13, weight: .medium).lineLimit(1).layoutPriority(1)
                Spacer(minLength: 8)
                if let hint { Text(hint).scaledFont(11.5).foregroundStyle(.secondary).lineLimit(1) }
            }
            .padding(.horizontal, Tokens.Space.s8).frame(height: 29)
        }
        .help(hint ?? "")
        .accessibilityAddTraits(ticked ? .isSelected : [])
    }
}

/// The title of a row of options.
struct PanelTitle: View {
    let text: String

    var body: some View {
        Text(text.uppercased()).scaledFont(10.5, weight: .semibold).tracking(0.6).foregroundStyle(.secondary)
    }
}

/// Green for the careful end of a scale, orange in the middle, red for the free end; of only two values the freer is orange.
func riskColor(_ index: Int, _ count: Int) -> Color {
    let t = Double(index) / Double(max(count - 1, 2))
    return t < 0.34 ? .green : t < 0.67 ? .orange : .red
}

/// An option as a title and its values as segments. `describes` adds a line on the chosen value; `note` is said there instead. With no
/// values (a model with nothing to choose) the note is all there is.
struct ChoiceRow: View {
    let scale: OptionScale
    var note: String?
    var describes = false
    let color: (Int, Int) -> Color
    let commit: (Int) -> Void
    /// The step chosen, until the host says it: the host answers after a moment, and until then the piece would go back and then jump.
    @State private var pending: Int?

    var body: some View {
        let steps = scale.steps
        let shown = pending ?? scale.index
        let chosen = steps.indices.contains(shown) ? steps[shown] : nil
        VStack(alignment: .leading, spacing: Tokens.Space.s5) {
            PanelTitle(text: scale.title)
            if steps.isEmpty == false {
                SegmentedChoice(
                    options: steps.indices.map { (value: $0, title: shortChoiceLabel(option: scale.id, value: steps[$0].id, label: steps[$0].label), icon: nil) },
                    selection: Binding(get: { shown }, set: { step in
                        guard step != shown else { return }
                        pending = step
                        commit(step)
                    }),
                    tint: color(shown, steps.count), fills: true
                )
                .accessibilityLabel(scale.title)
            }
            if let line = note ?? (describes ? chosen.map { $0.detail ?? $0.label } : nil) {
                Text(line).scaledFont(11.5).foregroundStyle(.secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true).keepsPanelWidth()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s8)
        .onChange(of: scale.index) { _, now in if now == pending { pending = nil } }
        // dropped after two seconds, so a choice the host refused shows what it kept
        .task(id: pending) {
            guard pending != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            pending = nil
        }
    }
}
