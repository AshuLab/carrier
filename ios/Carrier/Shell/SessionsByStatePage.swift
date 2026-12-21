import CarrierCore
import CarrierUI
import SwiftUI

/// Some of the sessions, pushed from a project's page (the active ones in its base folder, `sessionsOfProject`, the match of the Projects list's count) or from a host's (all of its active ones): grouped by state as the Mac's list does, the snoozed ones last.
/// A tap opens the chat on the stack it is in; the swipes and menus of the Sessions tab stay there.
struct SessionsByStatePage: View {
    /// Both are asked as the page draws, so it follows what the servers say.
    let title: @MainActor () -> String
    let rows: @MainActor () -> [SessionRow]
    @Environment(\.openSession) private var openSession

    var body: some View {
        let rows = rows()
        TickingTimeline(every: 60) { context in
            let groups = projectSessionGroups(rows, now: context.date)
            ThemedList {
                if groups.isEmpty {
                    Section { EmptyStateView(icon: EmptyState.noSessions.icon, title: EmptyState.noSessions.title(), line: Copy.phoneNoSessionsLine()).frame(maxWidth: .infinity) }
                        .listRowBackground(Color.clear)
                }
                ForEach(groups) { group in
                    Section {
                        ForEach(group.rows, id: \.key) { row in
                            Button { openSession(row.key) } label: { SessionRowView(row: row, now: context.date).contentShape(Rectangle()) }
                                .buttonStyle(.plain)
                        }
                    } header: {
                        CountHeader(title: group.title, count: group.rows.count)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(Tokens.Space.s12)
            .smoothly(value: groups)
        }
        .navigationTitle(title())
        .navigationSubtitle(Copy.sessionsCount(count: rows.count))
    }
}

/// A group's header in a list: its title and, at the right, how many it holds.
struct CountHeader: View {
    let title: String
    let count: Int

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text("\(count)").monospacedDigit()
        }
        .scaledFont(12, weight: .semibold).foregroundStyle(.secondary).textCase(nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
