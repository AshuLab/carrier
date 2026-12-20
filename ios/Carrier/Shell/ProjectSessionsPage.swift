import CarrierCore
import CarrierUI
import SwiftUI

/// The sessions of one project, pushed from its page: the active ones of its server in its base folder (`sessionsOfProject`, the match of the Projects list's count) grouped by state as the Mac's list does, the snoozed ones last.
/// A tap opens the chat on the Projects stack; the swipes and menus of the Sessions tab stay there.
struct ProjectSessionsPage: View {
    let route: ProjectSessionsRoute
    let list: SessionsList
    let picker: NewSessionPicker
    @Environment(\.openSession) private var openSession

    var body: some View {
        let project = picker.sections.flatMap(\.projects).first { $0.id == route.id }
        let rows = project.map { sessionsOfProject($0, in: list.rows) } ?? []
        TickingTimeline(every: 60) { context in
            let groups = projectSessionGroups(rows, now: context.date)
            List {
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
                        HStack {
                            Text(group.title)
                            Spacer()
                            Text("\(group.rows.count)").monospacedDigit()
                        }
                        .scaledFont(12, weight: .semibold).foregroundStyle(.secondary).textCase(nil)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(Tokens.Space.s12)
            .smoothly(value: groups)
        }
        .navigationTitle(project?.row.name ?? "")
        .navigationSubtitle(Copy.sessionsCount(count: rows.count))
    }
}
