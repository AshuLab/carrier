import CarrierCore
import CarrierUI
import SwiftUI

/// What a project is in a navigation path: its server and folder (`PickerProject.id`), so the page is read again from what the servers say now.
struct ProjectRoute: Hashable { let id: String }

/// The list of a project's sessions, pushed from its page.
struct ProjectSessionsRoute: Hashable { let id: String }

/// The Projects tab: the projects of every server that answers (the list the new session's picker reads, `NewSessionPicker`), one rounded group for each server, with the search and the one filter button at the top right of the title.
/// A row shows how many sessions the project has (`projectCounts`, from the shared `SessionsList` rows by server and base folder) and opens the project's page. A server that does not answer is listed by its state, dimmed, with no projects.
/// The stack also holds what the page opens: the list of the project's sessions and their chats.
struct ProjectsScreen: View {
    let servers: PhoneServers
    /// The sessions of every server, shared with the Sessions tab: the counts and the project's sessions are read from its rows.
    let list: SessionsList
    /// The shell's picker, which reads the servers while the app is on screen: the round button's menu offers its latest projects too, and the page reads each server's project model from it.
    @Bindable var picker: NewSessionPicker
    @State private var filter = PhoneProjectFilter()
    @Binding var path: NavigationPath
    /// What the side menu opens over the list.
    private let pages: MenuPages

    init(servers: PhoneServers, list: SessionsList, picker: NewSessionPicker, path: Binding<NavigationPath>, checks: ServerChecks) {
        pages = MenuPages(servers: servers, list: list, picker: picker, checks: checks, path: path, projects: false)
        self.servers = servers
        self.list = list
        self.picker = picker
        _path = path
    }

    var body: some View {
        NavigationStack(path: $path) { screen }
            .opensChats($path)
            .task { await openFixturePage() }
    }

    /// Fixture mode's `--fixture-project-page <name>`: opens that project's page once its server has listed it.
    private func openFixturePage() async {
        guard servers.fixtureMode, let name = servers.script.projectPage else { return }
        func find() -> PickerProject? { picker.sections.flatMap(\.projects).first { $0.row.name == name } }
        for _ in 0..<100 where find() == nil && Task.isCancelled == false { try? await Task.sleep(for: .milliseconds(100)) }
        guard let found = find() else { return }
        path.append(ProjectRoute(id: found.id))
        if servers.script.projectSessions { path.append(ProjectSessionsRoute(id: found.id)) }
    }

    private var searching: Bool { picker.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false }

    private var screen: some View {
        @Bindable var picker = picker
        let counts = projectCounts(picker.sections, sessions: list.rows)
        let sections = phoneProjectSections(picker.sections, counts: counts, filter: filter, searching: searching)
        let hosts = picker.sections.map { (id: $0.id, name: $0.name) }
        return ThemedList {
            if sections.isEmpty, picker.sections.isEmpty == false {
                // what the search typed, or else what the filter keeps (the Sessions tab's words for both), as the Sessions tab shows its own
                Section { NoProjectsMatch(line: searching ? EmptyState.noResultsLine(for: picker.query.trimmingCharacters(in: .whitespacesAndNewlines)) : EmptyState.noSessionsMatch.line()) }
                    .listRowBackground(Color.clear)
            }
            ForEach(sections) { section in
                Section {
                    HostProjectRows(section: section, counts: counts, emptySize: .compact)
                } header: {
                    header(of: section)
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Tokens.Space.s12)
        .smoothly(value: sections)
        .connectionCapsuleAbove(servers)
        .projectsTitle(Copy.phoneProjectsTitle(), subtitle: subtitle(sections, hosts: hosts))
        .searchable(text: $picker.query, placement: .toolbar, prompt: Copy.projectsSearch())
        .searchMinimized()
        .toolbar { ToolbarItem(placement: .topBarTrailing) { ProjectsFilterMenu(filter: $filter, hosts: hosts) } }
        .modifier(pages)
        .projectDestinations(servers: servers, list: list, picker: picker)
        .chatDestinations(servers: servers, list: list)
        .task(id: picker.answering) { await picker.refresh() }
        .refreshable { await picker.refresh() }
    }

    /// Under the title only while a filter or a search is on: what the filter keeps, or how many projects the search found.
    private func subtitle(_ sections: [PickerSection], hosts: [(id: String, name: String)]) -> String? {
        searching ? Copy.projectsHostCount(count: sections.reduce(0) { $0 + $1.projects.count }) : filter.summary(hosts: hosts)
    }

    /// The server's icon and name at the left and how many projects it shows at the right, as the Sessions groups say theirs; a server that does not answer is dimmed and says so instead.
    private func header(of section: PickerSection) -> some View {
        let color = servers.hostColors[section.id]
        return HStack(spacing: Tokens.Space.s8) {
            HostGlyph(icon: section.icon, size: 16).foregroundStyle(color?.textColor ?? Color.secondary).accessibilityHidden(true)
                // the icon is taller than the words: it takes no height, so this header is as high as one without an icon
                .frame(height: 0)
            Text(section.name).lineLimit(1)
            Spacer(minLength: Tokens.Space.s4)
            if section.answers {
                Text("\(section.projects.count)").monospacedDigit()
            } else {
                Text(section.status).foregroundStyle(Color(Tokens.Status.attention)).lineLimit(1)
            }
        }
        .scaledFont(12, weight: .semibold).foregroundStyle(.secondary).textCase(nil)
        .opacity(section.answers ? 1 : 0.55)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// What a server's group shows: its projects, skeleton rows while it is read, why it could not say them, or what to do when it has none.
struct HostProjectRows: View {
    let section: PickerSection
    let counts: [String: Int]
    var emptySize = EmptyStateSize.regular
    @Environment(\.shell) private var shell

    var body: some View {
        if section.loading {
            ForEach(0..<3, id: \.self) { SkeletonRow(variant: $0) }.accessibilityLabel(section.status)
        } else if section.hasNone {
            EmptyStateView(
                icon: .folder, title: Copy.projectsHostEmpty(), line: Copy.phoneHostNoProjects(),
                action: (Copy.projectsOpenFolderTitle(), { shell.addProject(.folder(host: section.id)) }), other: (Copy.projectsNewTitle(), { shell.addProject(.newProject(host: section.id)) }),
                size: emptySize
            )
            .frame(maxWidth: .infinity)
        } else if let note = section.note {
            Text(note).scaledFont(14).foregroundStyle(.secondary)
        } else {
            ForEach(section.projects) { ProjectRowView(project: $0, sessions: counts[$0.id] ?? 0) }
        }
    }
}

/// A search or a filter that leaves no project, as the Sessions tab says its own: the magnifier, "No results" and `line`.
struct NoProjectsMatch: View {
    let line: String

    var body: some View {
        EmptyStateView(icon: .search, title: EmptyState.noResults.title(), line: line).frame(maxWidth: .infinity)
    }
}

/// A project: its tile, its name and its repository or folder, and at the end how many sessions it has (nothing when none) and a chevron; a tap opens its page.
struct ProjectRowView: View {
    let project: PickerProject
    let sessions: Int

    var body: some View {
        NavigationLink(value: ProjectRoute(id: project.id)) {
            HStack(spacing: Tokens.Space.s12) {
                ProjectTileView(tile: project.row.tile, side: 38)
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    Text(project.row.name).scaledFont(15, weight: .medium).lineLimit(1)
                    Text(project.row.repo ?? project.row.path).scaledFont(12).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                Spacer(minLength: Tokens.Space.s4)
                if sessions > 0 { Text(Copy.sessionsCount(count: sessions)).scaledFont(13).foregroundStyle(.secondary).lineLimit(1) }
            }
            .padding(.vertical, Tokens.Space.s2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([project.row.name, project.row.repo, sessions > 0 ? Copy.sessionsCount(count: sessions) : nil].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
    }
}

extension View {
    /// A project's page and the list of its sessions, for the root of a stack that holds `ProjectRowView`s.
    func projectDestinations(servers: PhoneServers, list: SessionsList, picker: NewSessionPicker) -> some View {
        navigationDestination(for: ProjectRoute.self) { ProjectPageScreen(route: $0, servers: servers, list: list, picker: picker).toolbarVisibility(.hidden, for: .tabBar) }
            .navigationDestination(for: ProjectSessionsRoute.self) { route in
                @MainActor func project() -> PickerProject? { picker.sections.flatMap(\.projects).first { $0.id == route.id } }
                return SessionsByStatePage(title: { project()?.row.name ?? "" }, rows: { project().map { sessionsOfProject($0, in: list.allRows) } ?? [] })
                    .toolbarVisibility(.hidden, for: .tabBar)
            }
    }
}
