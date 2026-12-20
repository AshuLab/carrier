import CarrierCore
import CarrierUI
import SwiftUI

/// The filter button of the Sessions bar: a native menu with three submenus, Server, Agent and State, each "All" and its options with a checkmark on the chosen one. A dot on the button says one is on.
struct SessionsFilterMenu: View {
    @Bindable var list: SessionsList

    /// The order the list draws its groups in.
    private static let states: [SessionStatus] = [.needsYou, .working, .unread, .idle, .asleep]

    private var agents: [String] { Set(list.rows.map(\.agent)).sorted() }

    var body: some View {
        Menu {
            if list.hosts.count > 1 {
                Picker(Copy.phoneFilterServer(), selection: Binding(get: { list.filter.server }, set: { list.filter.choose(server: $0) })) {
                    Text(Copy.phoneFilterAll()).tag(String?.none)
                    ForEach(list.hosts) { Text($0.name).tag(String?.some($0.id)) }
                }
                .pickerStyle(.menu)
            }
            if agents.isEmpty == false {
                Picker(Copy.sessionsFilterAgent(), selection: Binding(get: { list.filter.agent }, set: { list.filter.choose(agent: $0) })) {
                    Text(Copy.phoneFilterAll()).tag(String?.none)
                    ForEach(agents, id: \.self) { Text($0).tag(String?.some($0)) }
                }
                .pickerStyle(.menu)
            }
            Picker(Copy.phoneFilterState(), selection: Binding(get: { list.filter.status }, set: { list.filter.choose(status: $0) })) {
                Text(Copy.phoneFilterAll()).tag(SessionStatus?.none)
                ForEach(Self.states, id: \.self) { Text($0.title()).tag(SessionStatus?.some($0)) }
            }
            .pickerStyle(.menu)
        } label: {
            Image(systemName: "line.3.horizontal.decrease")
        }
        .overlay(alignment: .topTrailing) {
            if list.filter.count > 0 { Circle().fill(Color.accentColor).frame(width: Tokens.Space.s8, height: Tokens.Space.s8).offset(x: -2, y: 4).allowsHitTesting(false) }
        }
        .accessibilityLabel(Copy.sessionsFilter())
        .accessibilityValue(list.filter.count > 0 ? list.filter.summary(hosts: list.hosts) ?? "" : "")
    }
}
