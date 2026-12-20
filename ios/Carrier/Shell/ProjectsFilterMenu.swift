import CarrierCore
import CarrierUI
import SwiftUI

/// The one button of the Projects bar for sort and filter, the Sessions one's way: a native menu with Sort by (an inline picker), Show (an inline picker) and, with two or more servers, the Server submenu of ticks that stays open while
/// several are ticked, then Clear filters while any is on. The button carries how many filters are on.
struct ProjectsFilterMenu: View {
    @Binding var filter: PhoneProjectFilter
    /// The servers the person has, to tick.
    let hosts: [(id: String, name: String)]

    private func ticked(_ id: String) -> Binding<Bool> {
        Binding(get: { filter.hosts.contains(id) }, set: { on in if on { filter.hosts.insert(id) } else { filter.hosts.remove(id) } })
    }

    var body: some View {
        Menu {
            Picker(Copy.sessionsSortBy(), selection: $filter.sort) {
                ForEach(PhoneProjectSort.allCases, id: \.self) { Text($0.title()).tag($0) }
            }
            .pickerStyle(.inline)
            Picker(Copy.sessionsFilterShow(), selection: $filter.show) {
                ForEach(PhoneProjectShow.allCases, id: \.self) { Text($0.title()).tag($0) }
            }
            .pickerStyle(.inline)
            if hosts.count > 1 {
                Menu {
                    ForEach(hosts, id: \.id) { Toggle($0.name, isOn: ticked($0.id)) }.menuActionDismissBehavior(.disabled)
                } label: {
                    Text(Copy.phoneFilterServer())
                    Text(filter.hosts.isEmpty ? Copy.phoneFilterAll() : "\(filter.hosts.count)")
                }
            }
            if filter.count > 0 {
                Button(Copy.sessionsClearFilters()) { filter.show = .all; filter.hosts = [] }
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease")
        }
        .overlay(alignment: .topTrailing) {
            if filter.count > 0 {
                Text("\(filter.count)").scaledFont(10, weight: .bold).foregroundStyle(.white).padding(.horizontal, Tokens.Space.s4)
                    .frame(minWidth: 14, minHeight: 14).background(Capsule().fill(Color.accentColor)).offset(x: 2, y: 2).allowsHitTesting(false)
            }
        }
        .accessibilityLabel(Copy.sessionsFilter())
        .accessibilityValue(filter.summary(hosts: hosts) ?? "")
    }
}
