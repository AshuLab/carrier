import CarrierCore
import CarrierUI
import SwiftUI

/// The archived sessions, grouped by when they were archived, each with the line that says when the clock deletes it. A swipe restores one or deletes it, after the question every delete asks.
/// Its own search is always there and matches what the list's does (title, project, agent).
struct ArchiveView: View {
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
            let page = phoneArchivePage(list.rows, query: query, hosts: list.hosts, now: context.date)
            ThemedList {
                if let empty = page.emptyState {
                    Section { EmptyStateView(icon: empty.icon, title: empty.title(), line: empty.line()).frame(maxWidth: .infinity) }
                        .listRowBackground(Color.clear)
                }
                ForEach(page.groups, id: \.title) { group in
                    Section {
                        ForEach(group.rows, id: \.key) { row in
                            Button { open(row.key) } label: {
                                SessionRowView(row: row, host: showsHosts ? list.hosts.first { $0.id == row.host } : nil, now: context.date, note: page.notes[row.key])
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                                .openRow(openKey == row.key)
                                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                    Button { list.restore(row) } label: { Label(Copy.sessionRestore(), systemImage: "arrow.uturn.backward") }.tint(.accentColor)
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) { list.delete(row) } label: { Label(Copy.sessionDelete(), systemImage: "trash") }
                                }
                                .contextMenu { SessionMenuView(row: row, list: list) { newTitle = row.titled ? row.title : ""; renaming = row } }
                        }
                    } header: {
                        Text(group.title).scaledFont(12, weight: .semibold).foregroundStyle(.secondary).textCase(nil)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .smoothly(value: page.groups.map(\.rows.count))
        }
        .navigationTitle(Copy.archiveTitle())
        .navigationSubtitle(phoneArchivePage(list.rows, query: query, hosts: list.hosts).subtitle)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Copy.archiveSearch())
        .sessionAlerts(list: list, renaming: $renaming, title: $newTitle)
    }
}
