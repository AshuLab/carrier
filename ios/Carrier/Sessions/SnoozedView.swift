import CarrierCore
import CarrierUI
import SwiftUI

/// The sessions put off for later, soonest back first, in the day each comes back. A swipe brings one back now.
struct SnoozedView: View {
    let list: SessionsList
    let showsHosts: Bool
    let showServers: () -> Void
    /// Opens a session's chat on the Sessions stack, as the main list does.
    let open: (SessionKey) -> Void
    @State private var query = ""
    @State private var renaming: SessionRow?
    @State private var newTitle = ""

    var body: some View {
        TickingTimeline(every: 60) { context in
            let groups = snoozedGroups(list.rows, query: query, hosts: list.hosts, now: context.date)
            List {
                if groups.isEmpty {
                    Section {
                        EmptyStateView(icon: .clock, title: Copy.phoneNothingSnoozedTitle(), line: Copy.phoneNothingSnoozedLine()).frame(maxWidth: .infinity)
                    }
                    .listRowBackground(Color.clear)
                }
                ForEach(groups, id: \.title) { group in
                    Section {
                        ForEach(group.rows, id: \.key) { row in
                            Button { open(row.key) } label: {
                                SessionRowView(row: row, showsWorkspace: true, host: showsHosts ? list.hosts.first { $0.id == row.host } : nil, now: context.date)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button { list.snooze(row.key, until: nil) } label: { Label(Copy.sessionUnsnooze(), systemImage: "bell") }.tint(.purple)
                                }
                                .contextMenu { SessionMenuView(row: row, list: list) { newTitle = row.titled ? row.title : ""; renaming = row } }
                        }
                    } header: {
                        Text(group.title).scaledFont(12, weight: .semibold).foregroundStyle(.secondary).textCase(nil)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .animation(.smooth(duration: 0.25), value: groups.map(\.rows.count))
        }
        .navigationTitle(Copy.snoozedTitle())
        .searchable(text: $query, prompt: Copy.sessionsSearch())
        .sessionAlerts(list: list, renaming: $renaming, title: $newTitle)
    }
}
