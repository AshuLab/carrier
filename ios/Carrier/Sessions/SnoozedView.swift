import CarrierCore
import CarrierUI
import SwiftUI

/// The sessions put off for later, grouped by the day each comes back, with the time it does at the right of its row. A swipe brings one back now. Its own search is always there and matches what the list's does (title, project, agent).
struct SnoozedView: View {
    let list: SessionsList
    let showsHosts: Bool
    /// The session open beside the list, on a wide screen.
    var openKey: SessionKey?
    /// Opens a session's chat on the Sessions stack, as the main list does.
    let open: (SessionKey) -> Void
    @State private var query = ""
    @State private var renaming: SessionRow?
    @State private var newTitle = ""

    var body: some View {
        TickingTimeline(every: 60) { context in
            let groups = snoozedDayGroups(list.rows, query: query, hosts: list.hosts, now: context.date)
            ThemedList {
                if groups.isEmpty {
                    let searched = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                    Section {
                        if searched {
                            EmptyStateView(icon: EmptyState.noSessionsMatch.icon, title: EmptyState.noSessionsMatch.title(), line: EmptyState.noSessionsMatch.line()).frame(maxWidth: .infinity)
                        } else {
                            EmptyStateView(icon: .clock, title: Copy.phoneNothingSnoozedTitle(), line: Copy.phoneNothingSnoozedLine()).frame(maxWidth: .infinity)
                        }
                    }
                    .listRowBackground(Color.clear)
                }
                ForEach(groups, id: \.title) { group in
                    Section {
                        ForEach(group.rows, id: \.key) { row in
                            Button { open(row.key) } label: {
                                SessionRowView(row: row, host: showsHosts ? list.hosts.first { $0.id == row.host } : nil, now: context.date)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                                .openRow(openKey == row.key)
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
            .smoothly(value: groups.map(\.rows.count))
        }
        .navigationTitle(Copy.snoozedTitle())
        .navigationSubtitle(query.isEmpty ? Copy.phoneSnoozedLine(count: list.snoozedCount) : Copy.sessionsResultCount(count: snoozedDayGroups(list.rows, query: query, hosts: list.hosts).flatMap(\.rows).count))
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Copy.snoozedSearch())
        .sessionAlerts(list: list, renaming: $renaming, title: $newTitle)
    }
}
