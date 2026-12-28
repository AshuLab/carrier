import CarrierCore
import CarrierUI
import SwiftUI

/// The Fleet section: its name and Fleet's state as a pill with the search and the grouping menu, and its slots as bars under
/// them, nothing else; the epics follow it. Choosing it shows the Carrier home. Hovering it shows
/// the uptime and the rate limit. Without an `engine.json` it says Stopped and the page is Fleet's setup.
struct CarrierRow: View {
    /// The programs Fleet needs are part of its state (`FleetModel.state`): the row draws again when they change.
    @ObservedObject private var setup = SetupController.shared
    @ObservedObject private var start = StartController.shared
    let state: ConnectionState?
    let selected: Bool
    /// Folded, the row is its state and slots; unfolded, it also has the search and the grouping menu, and the epics follow.
    let unfolded: Bool
    /// Without epics there is nothing to search, so the magnifier is dimmed.
    let hasEpics: Bool
    let select: () -> Void
    @Binding var groupBy: GroupBy
    /// Whether the search field is open under the row; the list owns the field.
    @Binding var searching: Bool
    @State private var groupMenu = false

    var body: some View {
        let fleet = FleetModel.shared.state(state)
        let card = fleet.card(state, lastTotal: SidebarStore().slotsTotal)
        let badge = fleetRowBadge(fleet, connection: state, starting: start.starting, failure: start.failure?.reason)
        let snapshot: PanelSnapshot? = if case .running(let snapshot)? = state { snapshot } else { nil }
        let failed = snapshot == nil && start.starting == false && start.failure != nil
        // the hover: running says the uptime and the rate limit; an incompatible engine says why
        let detail: String? = if let snapshot { Self.hover(snapshot) } else if case .incompatible(let update)? = state { update ?? state?.menuLine() } else { nil }
        SidebarSectionRow(title: Copy.fleetName(), icon: .send, selected: selected, keepActions: groupMenu || searching, action: select, actions: {
            Badge(badge, tone: failed ? .danger : Self.tone(card.kind))
            // the home has the same button, larger
            if selected == false, let button = fleetRowButton(fleetControl(fleet, connection: state, starting: start.starting, failure: start.failure?.reason)) {
                IconButton(icon: button == .pause ? .pauseFilled : .playFilled, name: Self.name(button), filled: true) { button.press() }
            }
        }, hoverActions: {
            // the epics exist only while Carrier answers, so there is nothing to search or group before
            if snapshot != nil && unfolded {
                IconButton(
                    icon: .search, name: searching ? Copy.sidebarCloseEpicSearch() : Copy.sidebarSearchEpics(), enabled: hasEpics, why: Copy.sidebarNoEpicsToSearch(),
                    shortcut: "⌘F", pressed: searching
                ) {
                    searching.toggle()
                }
                IconButton(icon: .dots, name: Copy.sidebarGroupEpicsBy()) { groupMenu = true }
                    .popover(isPresented: $groupMenu, arrowEdge: .trailing) {
                        ChoiceMenu(
                            title: Copy.sidebarGroupBy(), options: GroupBy.allCases.map { ($0.title, $0) }, selection: $groupBy,
                            close: { groupMenu = false }
                        )
                    }
            }
        }, below: {
            if let slots = card.slots {
                HStack(spacing: Tokens.Space.s8) {
                    SegmentedProgress(done: slots.busy, total: slots.total, tint: Self.tint(card.kind))
                    Text("\(slots.busy)/\(slots.total)").scaledFont(11).monospacedDigit().foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Copy.sidebarSlotsBusy(busy: slots.busy, total: slots.total))
            }
        })
        .help(([detail, Copy.sidebarCarrierHelp()].compactMap { $0 }).joined(separator: "\n"))
        // remembered so a stopped engine, even after a relaunch, still draws its slots
        .onChange(of: snapshot?.slots.total, initial: true) { if let total = snapshot?.slots.total { SidebarStore().slotsTotal = total } }
    }

    private static func name(_ button: FleetButton) -> String {
        switch button {
        case .pause: Copy.sidebarPauseFleet()
        case .resume: Copy.sidebarResumeFleet()
        default: Copy.sidebarStartFleet()
        }
    }

    private static func tint(_ kind: CarrierCardState.Kind) -> Color {
        switch kind {
        case .running: .blue
        case .paused, .stopping, .problem: .attention
        case .idle, .stopped, .connecting: .gray
        }
    }

    private static func tone(_ kind: CarrierCardState.Kind) -> BadgeTone {
        switch kind {
        case .running: .info
        case .paused, .stopping, .problem: .warning
        case .idle, .stopped, .connecting: .neutral
        }
    }

    private static func hover(_ snapshot: PanelSnapshot) -> String {
        let box = carrierBox(snapshot)
        return ([box.uptime] + box.rows.map { "\($0.label): \($0.value)" }).joined(separator: " · ")
    }
}

extension GroupBy {
    var title: String { self == .status ? Copy.sidebarGroupByStatus() : Copy.sidebarGroupByRepository() }
}

/// A popover of choices, one ticked; choosing one closes it.
struct ChoiceMenu<Value: Hashable>: View {
    let title: String
    let options: [(title: String, value: Value)]
    @Binding var selection: Value
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s2) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, Tokens.Space.s8).padding(.bottom, Tokens.Space.s2)
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                CheckRow(option.title, chosen: selection == option.value) {
                    selection = option.value
                    close()
                }
            }
        }
        .padding(Tokens.Space.s12)
        .frame(width: 160)
    }
}
