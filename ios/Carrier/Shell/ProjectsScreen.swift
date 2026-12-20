import CarrierCore
import CarrierUI
import SwiftUI

/// The Projects tab: the projects of every server that answers, grouped by server (the list the new session's picker reads, `NewSessionPicker`), each with how many sessions it has and an orange count of those that need the person.
/// For now it is only a list: a row does nothing when tapped. A server that does not answer is listed by its state, dimmed, with no projects.
struct ProjectsScreen: View {
    let servers: PhoneServers
    /// The sessions of every server, shared with the Sessions tab: the counts are read from its rows.
    let list: SessionsList
    @State private var picker: NewSessionPicker

    init(servers: PhoneServers, list: SessionsList) {
        self.servers = servers
        self.list = list
        _picker = State(initialValue: NewSessionPicker(connections: servers.connections))
    }

    var body: some View {
        let sections = picker.sections
        let counts = projectCounts(sections, sessions: list.rows)
        NavigationStack {
            List {
                ForEach(sections) { section in
                    Section {
                        content(of: section, counts: counts)
                    } header: {
                        header(of: section)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(Tokens.Space.s12)
            .smoothly(value: sections)
            .navigationTitle(Copy.phoneProjectsTitle())
            .navigationSubtitle(projectsSubtitle(sections))
            .tabBarRoot(.projects)
            .task(id: picker.answering) { await picker.refresh() }
            .refreshable { await picker.refresh() }
        }
    }

    @ViewBuilder private func content(of section: PickerSection, counts: [String: ProjectCounts]) -> some View {
        if section.loading {
            ForEach(0..<3, id: \.self) { SkeletonRow(variant: $0) }.accessibilityLabel(section.status)
        } else if let note = section.note {
            Text(note).scaledFont(14).foregroundStyle(.secondary)
        } else {
            ForEach(section.projects) { row($0, counts: counts[$0.id] ?? ProjectCounts()) }
        }
    }

    /// The server's icon and name, and "5 projects" or its state at the end; a server that does not answer is dimmed.
    private func header(of section: PickerSection) -> some View {
        let color = servers.hostColors[section.id]
        return HStack(spacing: Tokens.Space.s8) {
            HostGlyph(icon: section.icon, size: 16).foregroundStyle(color?.textColor ?? Color.secondary).accessibilityHidden(true)
            Text(section.name).scaledFont(13, weight: .semibold).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: Tokens.Space.s4)
            Text(section.status).scaledFont(12).foregroundStyle(section.answers ? Color.secondary : Color(Tokens.Status.attention)).lineLimit(1)
        }
        .textCase(nil)
        .opacity(section.answers ? 1 : 0.55)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// A project: its tile, its name and its repository or folder, and at the end its sessions, with the orange count of those that need the person.
    private func row(_ project: PickerProject, counts: ProjectCounts) -> some View {
        HStack(spacing: Tokens.Space.s12) {
            ProjectTileView(tile: project.row.tile)
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(project.row.name).scaledFont(16, weight: .medium).foregroundStyle(.primary).lineLimit(1)
                Text(project.row.repo ?? project.row.path).scaledFont(12).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: Tokens.Space.s4)
            if counts.needYou > 0 {
                Text("\(counts.needYou)").scaledFont(11, weight: .bold).foregroundStyle(.white).padding(.horizontal, Tokens.Space.s5)
                    .frame(minWidth: 18, minHeight: 18).background(Capsule().fill(Color(Tokens.Status.attention)))
            }
            Text(Copy.phoneProjectSessions(count: counts.sessions)).scaledFont(13).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([project.row.name, project.row.repo, Copy.phoneProjectSessions(count: counts.sessions), counts.needYou > 0 ? Copy.phoneProjectNeedYou(count: counts.needYou) : nil].compactMap { $0 }.joined(separator: ", "))
    }
}
