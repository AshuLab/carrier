import CarrierCore
import CarrierUI
import SwiftUI

/// The sort and what to show, by state, agent and (with two or more servers) server, in a sheet: nothing ticked in a kind shows everything of it. It edits the list's filter, which it keeps while the app runs.
struct SessionFilterSheet: View {
    let list: SessionsList
    @Environment(\.dismiss) private var dismiss

    private func ticked<Value: Hashable>(_ set: WritableKeyPath<SessionFilter, Set<Value>>, _ value: Value) -> Binding<Bool> {
        Binding(
            get: { list.filter[keyPath: set].contains(value) },
            set: { on in
                if on { list.filter[keyPath: set].insert(value) } else { list.filter[keyPath: set].remove(value) }
            })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(Copy.sessionsSortBy()) {
                    Picker(Copy.sessionsSortBy(), selection: Binding(get: { list.sort }, set: { list.setSort($0) })) {
                        ForEach(offeredSessionSorts(hostCount: list.hosts.count), id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.inline).labelsHidden()
                }
                Section(Copy.phoneFilterState()) {
                    ForEach(SessionFilter.offeredStatuses, id: \.self) { Toggle($0.title(), isOn: ticked(\.statuses, $0)) }
                }
                let agents = Set(list.rows.map(\.agent)).sorted()
                if agents.isEmpty == false {
                    Section(Copy.sessionsFilterAgent()) {
                        ForEach(agents, id: \.self) { Toggle($0, isOn: ticked(\.agents, $0)) }
                    }
                }
                if list.hosts.count > 1 {
                    Section(Copy.sessionsFilterHost()) {
                        ForEach(list.hosts) { host in
                            Toggle(isOn: ticked(\.hosts, host.id)) {
                                HStack(spacing: Tokens.Space.s8) {
                                    HostGlyph(icon: host.icon, size: 14).foregroundStyle(.secondary)
                                    Text(host.name).lineLimit(1)
                                    if let note = host.filterNote() { Text(note).scaledFont(12).foregroundStyle(.secondary).lineLimit(1) }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(Copy.phoneSortFilterTitle())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(Copy.phoneFilterClear()) { list.filter = SessionFilter() }.disabled(list.filter.count == 0)
                }
                ToolbarItem(placement: .confirmationAction) { Button(Copy.phoneFilterDone()) { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
