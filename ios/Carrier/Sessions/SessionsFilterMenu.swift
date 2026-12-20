import CarrierCore
import CarrierUI
import SwiftUI

/// The one button of the Sessions bar for sort and filter, as the Mac's: a native menu with Sort by (one of the Mac's sorts, By state to begin with, By server only with more than one server) and the submenus Show, Agent and Server, whose ticks stay while the person ticks several.
/// The button carries how many filters are on, and the menu ends with Clear filters while any is.
struct SessionsFilterMenu: View {
    @Bindable var list: SessionsList

    private var agents: [String] { Set(list.rows.map(\.agent)).sorted() }

    private func ticked<Value: Hashable>(_ set: WritableKeyPath<SessionFilter, Set<Value>>, _ value: Value) -> Binding<Bool> {
        Binding(
            get: { list.filter[keyPath: set].contains(value) },
            set: { on in
                if on { list.filter[keyPath: set].insert(value) } else { list.filter[keyPath: set].remove(value) }
            })
    }

    /// A submenu of ticks: its title and, under it, how many are on ("All" with none).
    private func ticks<Content: View>(_ title: String, on count: Int, @ViewBuilder _ content: () -> Content) -> some View {
        Menu {
            content().menuActionDismissBehavior(.disabled)
        } label: {
            Text(title)
            Text(count > 0 ? "\(count)" : Copy.phoneFilterAll())
        }
    }

    var body: some View {
        Menu {
            Picker(Copy.sessionsSortBy(), selection: Binding(get: { list.sort }, set: { list.setSort($0) })) {
                ForEach(list.sorts, id: \.self) { Text($0 == .host ? Copy.phoneSortByServer() : $0.menuTitle).tag($0) }
            }
            .pickerStyle(.inline)
            ticks(Copy.sessionsFilterShow(), on: list.filter.statuses.count) {
                ForEach(SessionFilter.offeredStatuses, id: \.self) { Toggle($0.title(), isOn: ticked(\.statuses, $0)) }
            }
            if agents.isEmpty == false {
                ticks(Copy.sessionsFilterAgent(), on: list.filter.agents.count) {
                    ForEach(agents, id: \.self) { Toggle($0, isOn: ticked(\.agents, $0)) }
                }
            }
            if list.hosts.count > 1 {
                ticks(Copy.phoneFilterServer(), on: list.filter.hosts.count) {
                    ForEach(list.hosts) { Toggle($0.name, isOn: ticked(\.hosts, $0.id)) }
                }
            }
            if list.filter.count > 0 {
                Button(Copy.sessionsClearFilters()) { list.filter = SessionFilter() }
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease")
        }
        .overlay(alignment: .topTrailing) {
            if list.filter.count > 0 {
                Text("\(list.filter.count)").scaledFont(10, weight: .bold).foregroundStyle(.white).padding(.horizontal, Tokens.Space.s4)
                    .frame(minWidth: 14, minHeight: 14).background(Capsule().fill(Color.accentColor)).offset(x: 2, y: 2).allowsHitTesting(false)
            }
        }
        .accessibilityLabel(Copy.sessionsFilter())
        .accessibilityValue(list.filter.count > 0 ? list.filter.summary(hosts: list.hosts) ?? "" : "")
    }
}
