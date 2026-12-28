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

/// The accounts, each its mark and its name; the one shown is in full ink with a line on the divider the row rests on, no box behind it. A dot marks the one a
/// role has now. When the names do not fit, only the chosen one keeps its name (the marks of the others are what tells them apart); when even the marks do not
/// fit the row slides sideways to the chosen one and fades at its end.
struct AccountTabs: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.pieceTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let tabs: [ProviderTab]
    /// The host whose accounts these are: their marks and names are that host's (docs/adr/server/0079).
    let host: String
    let shown: String?
    var marked: String?
    /// The provider cannot change now: the other tabs are off.
    var locked = false
    let select: (String) -> Void
    /// The tab under the pointer: a quiet line, the same as the chosen one's, slides to it as the pointer moves between tabs.
    @State private var hovered: String?
    @Namespace private var hoverLine

    /// The accent for the line and the dot: the accent itself where it keeps 3:1 over the panel, else lifted or deepened until it does (`SoftPill.edge`).
    private var line: Color { Color(SoftPill(tint: theme.accentRGBA(scheme == .dark ? .dark : .light), scheme: scheme == .dark ? .dark : .light).edge) }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(fills: true, allNames: true)
            row(fills: true, allNames: false)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) { row(fills: false, allNames: false) }
                    .onAppear { if let shown { proxy.scrollTo(shown, anchor: .center) } }
                    .onChange(of: shown) { _, now in if let now { proxy.scrollTo(now, anchor: .center) } }
            }
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.94), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
        }
        .padding(.horizontal, Tokens.Space.s5)
        .overlay(alignment: .bottom) { Divider() }
        // the line slides under the pointer, but not with Reduce Motion on: it is there at once
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: hovered)
        .keepsPanelWidth()
    }

    private func row(fills: Bool, allNames: Bool) -> some View {
        HStack(spacing: Tokens.Space.none) {
            ForEach(tabs) { tab in
                let on = tab.name == shown
                let enabled = tab.available && (locked == false || on)
                AccountTabButton(tab: tab, host: host, on: on, hovering: hovered == tab.name && enabled, marked: tab.name == marked, line: line, fills: fills, showsName: allNames || on, hoverLine: hoverLine, onHover: { hovered = $0 ? tab.name : (hovered == tab.name ? nil : hovered) }) { select(tab.name) }
                    .id(tab.name).disabled(enabled == false).opacity(enabled ? (tab.faint ? 0.4 : 1) : 0.3)
            }
        }
    }
}

private func tabLine(_ color: Color) -> some View {
    UnevenRoundedRectangle(topLeadingRadius: Tokens.Radius.hair, topTrailingRadius: Tokens.Radius.hair).fill(color).frame(height: 2).padding(.horizontal, Tokens.Space.s5)
}

private struct AccountTabButton: View {
    let tab: ProviderTab
    let host: String
    let on: Bool
    let hovering: Bool
    let marked: Bool
    let line: Color
    let fills: Bool
    let showsName: Bool
    let hoverLine: Namespace.ID
    let onHover: (Bool) -> Void
    let action: () -> Void

    private var shortName: String { ProviderIdentityStore.shared.shortName(of: tab.name, host: host) }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Space.s5) {
                AccountMark(account: tab.name, host: host, icon: tab.icon, size: 16)
                if showsName { Text(shortName).scaledFont(11.5, weight: on ? .semibold : .regular).lineLimit(1).fixedSize() }
            }
            .foregroundStyle(on ? Color.primary : Color.secondary)
            .padding(.horizontal, Tokens.Space.s10).frame(maxWidth: fills ? .infinity : nil, minHeight: 34)
            .overlay(alignment: .bottom) {
                if on {
                    tabLine(line)
                } else if hovering {
                    tabLine(Color.primary.opacity(0.3)).matchedGeometryEffect(id: "hover", in: hoverLine)
                }
            }
            .overlay(alignment: .topTrailing) {
                if marked { Circle().fill(line).frame(width: 5, height: 5).padding(Tokens.Space.s5) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover(perform: onHover)
        .help(tab.note.map { "\(tab.name) (\($0))" } ?? tab.name)// what VoiceOver and Voice Control say is what is drawn: the short name, which is the account's identity label when it has one
        .accessibilityLabel(shortName)
        .accessibilityAddTraits(on ? .isSelected : [])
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

/// The title of a group of models in the list: where they run.
struct ModelGroupTitle: View {
    let text: String

    var body: some View {
        Text(text).scaledFont(11, weight: .semibold).foregroundStyle(.secondary).padding(.horizontal, Tokens.Space.s8).padding(.top, Tokens.Space.s6)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The title of a row of options.
struct PanelTitle: View {
    let text: String

    var body: some View {
        Text(text.uppercased()).scaledFont(10.5, weight: .semibold).tracking(0.6).foregroundStyle(.secondary)
    }
}

/// An option as a title and its values as segments. `describes` adds a line on the chosen value; `note` is said there instead. With no
/// values (a model with nothing to choose) the note is all there is.
struct ChoiceRow: View {
    let scale: OptionScale
    var note: String?
    var describes = false
    /// The colour of the value at an index of a count, in the scheme in force: green for the careful end of a scale, orange in the middle and red for the free end (`riskTint`).
    let color: (Int, Int, ThemeScheme) -> RGBA
    @Environment(\.colorScheme) private var scheme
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
                    tint: color(shown, steps.count, scheme == .dark ? .dark : .light), fills: true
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
