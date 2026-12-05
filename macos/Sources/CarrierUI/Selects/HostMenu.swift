import CarrierCore
import SwiftUI

/// One host of `HostMenu`, as plain values so the piece names no model type: `icon` is made by the caller, `detail` is the quiet second line (the state in words) and `isEnabled` false
/// draws the row dimmed with its detail in orange, out of the keyboard's reach and not to be chosen (a host that cannot be reached).
public struct HostMenuItem: Identifiable {
    public let id: String
    public let icon: Image
    public let title: String
    public let detail: String
    public let isEnabled: Bool

    public init(id: String, icon: Image, title: String, detail: String, isEnabled: Bool = true) {
        (self.id, self.icon, self.title, self.detail, self.isEnabled) = (id, icon, title, detail, isEnabled)
    }
}

/// The menu `HostChip` opens, the content of the app's popover (the system draws its glass, edge, arrow and shadow): 250 pt wide. A small label heads it, then a row for each host (its icon, name and state under it, and a tick on the chosen one), a divider and one accent row (Add Remote Host…).
/// Up and Down move a fill through the rows that can be chosen, Return chooses the one it is on and Escape calls `dismiss`; the pointer moves the same fill. The words are all the caller's.
/// The piece draws only the menu: `.hostMenu(isPresented:...)` puts it under a chip and closes it on a click outside.
public struct HostMenu: View {
    let label: String
    let items: [HostMenuItem]
    let chosen: String?
    let addTitle: String
    let choose: (String) -> Void
    let add: () -> Void
    let dismiss: () -> Void

    public init(
        label: String, items: [HostMenuItem], chosen: String?, addTitle: String,
        choose: @escaping (String) -> Void, add: @escaping () -> Void, dismiss: @escaping () -> Void
    ) {
        (self.label, self.items, self.chosen, self.addTitle, self.choose, self.add, self.dismiss) = (label, items, chosen, addTitle, choose, add, dismiss)
    }

    /// What the keyboard can be on: a host that can be chosen, or the action at the end.
    private enum Stop: Hashable { case host(String), add }

    @Environment(\.pieceTheme) private var theme
    @State private var highlighted: Stop?
    @FocusState private var focused: Bool

    private var stops: [Stop] { items.filter(\.isEnabled).map { .host($0.id) } + [.add] }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s2) {
            Text(label).scaledFont(10.5, weight: .semibold).textCase(.uppercase).tracking(0.4).foregroundStyle(.secondary)
                .padding(.horizontal, Tokens.Space.s8).padding(.top, Tokens.Space.s2).padding(.bottom, Tokens.Space.s6).accessibilityAddTraits(.isHeader)
            ForEach(items) { item in hostRow(item) }
            SettingsDivider().padding(.top, Tokens.Space.s6).padding(.bottom, Tokens.Space.s2)
            addRow
        }
        .padding(Tokens.Space.s6)
        .frame(width: 250)
        // the popover is a separate window and does not take the app's tint: the theme's accent is set here, for the tick and the action
        .tint(theme.accent)
        .accessibilityElement(children: .contain).accessibilityLabel(label)
        .focusable().focused($focused).focusEffectDisabled()
        .onKeyPress(.downArrow) { move(1) }
        .onKeyPress(.upArrow) { move(-1) }
        .onKeyPress(.return) { activate(highlighted) }
        .onKeyPress(.escape) {
            dismiss()
            return .handled
        }
        .onAppear {
            highlighted = chosen.flatMap { id in items.first { $0.id == id && $0.isEnabled }.map { Stop.host($0.id) } } ?? stops.first
            focused = true
        }
    }

    private func hostRow(_ item: HostMenuItem) -> some View {
        let stop = Stop.host(item.id)
        return Button { if item.isEnabled { choose(item.id) } } label: {
            HStack(spacing: Tokens.Space.s10) {
                item.icon.foregroundStyle(.primary).frame(width: 16, height: 16)
                VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                    Text(item.title).scaledFont(13).lineLimit(1)
                    Text(item.detail).scaledFont(11).lineLimit(1).foregroundStyle(item.isEnabled ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.orange))
                }
                Spacer(minLength: Tokens.Space.s8)
                if item.id == chosen { ChosenMark() }
            }
            .opacity(item.isEnabled ? 1 : 0.6)
            .rowFace(highlighted: item.isEnabled && highlighted == stop) { if item.isEnabled { highlighted = stop } }
        }
        .buttonStyle(.plain)
        .disabled(item.isEnabled == false)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(item.id == chosen ? .isSelected : [])
    }

    private var addRow: some View {
        Button(action: add) {
            HStack(spacing: Tokens.Space.s10) {
                Image(systemName: "plus").scaledFont(13, weight: .medium).frame(width: 16, height: 16).accessibilityHidden(true)
                Text(addTitle).scaledFont(13).lineLimit(1)
                Spacer(minLength: Tokens.Space.none)
            }
            .foregroundStyle(theme.accent)
            .rowFace(highlighted: highlighted == .add) { highlighted = .add }
        }
        .buttonStyle(.plain)
    }

    private func move(_ step: Int) -> KeyPress.Result {
        let all = stops
        guard let at = highlighted.flatMap({ all.firstIndex(of: $0) }) else {
            highlighted = all.first
            return .handled
        }
        highlighted = all[min(max(at + step, 0), all.count - 1)]
        return .handled
    }

    private func activate(_ stop: Stop?) -> KeyPress.Result {
        switch stop {
        case .host(let id): choose(id)
        case .add: add()
        case nil: return .ignored
        }
        return .handled
    }
}

private extension View {
    /// What every row of the menu has: its padding, the fill it takes while the keyboard or the pointer is on it, and the pointer telling the menu it is there.
    func rowFace(highlighted: Bool, over: @escaping () -> Void) -> some View {
        padding(.horizontal, Tokens.Space.s8).padding(.vertical, Tokens.Space.s6)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous).fill(Color.primary.opacity(highlighted ? 0.1 : 0)))
            .contentShape(Rectangle())
            .onPointerOver { if $0 { over() } }
    }
}

extension View {
    /// Opens a `HostMenu` in the app's popover under this view (a `HostChip`) while `isPresented`, as the other pickers open theirs: choosing a host or the action closes it first and then calls
    /// `choose` or `add`; Escape and a click outside close it, as the popover does.
    public func hostMenu(
        isPresented: Binding<Bool>, label: String, items: [HostMenuItem], chosen: String?, addTitle: String,
        choose: @escaping (String) -> Void, add: @escaping () -> Void
    ) -> some View {
        popover(isPresented: isPresented, arrowEdge: .bottom) {
            HostMenu(
                label: label, items: items, chosen: chosen, addTitle: addTitle,
                choose: { id in
                    isPresented.wrappedValue = false
                    choose(id)
                },
                add: {
                    isPresented.wrappedValue = false
                    add()
                },
                dismiss: { isPresented.wrappedValue = false }
            )
        }
    }
}
