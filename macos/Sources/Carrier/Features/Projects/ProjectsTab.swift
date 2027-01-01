import AppKit
import CarrierCore
import CarrierUI
import SwiftUI
import UniformTypeIdentifiers

/// The Projects page of Settings (docs/specs/projects.md): the person's projects, one row each, and Add project, which takes a folder of the Mac. A row opens
/// the project as a screen of its own, a place of the window's history (‹ ›) named by its path, and Actions opens its actions screen. The rows are
/// `ProjectsModel`'s, which follows `projects.json`; the page has no automated test of its own.
struct ProjectsTabView: View {
    @Environment(\.pieceTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.settingsHeaderAction) private var headerAction
    @Environment(Viewing.self) private var viewing: Viewing?
    /// What each host said, left as it was while nobody can see the window.
    @State private var shown = LastSeen<[ProjectsHostRead]>()
    @State private var owner = UUID()
    let place: SettingsPlace
    let go: (SettingsPlace) -> Void
    var sessions: [SessionRow] = []
    /// The local engine's state: the epics a Stop watching would stop, which only a server that is this Mac's has (the others' are not known).
    var state: ConnectionState?
    /// This Mac's projects: what Add project adds to, and what the page's own section reads. Another host's are read through `others`.
    private let model = ProjectsModel.thisMac
    @State private var query = ""
    /// The host Add project was asked for, and the one whose folder for clones is being chosen.
    @State private var adding: String?
    @State private var movingClones: String?
    private let others = ProjectsHostsModel.shared
    private var seen: Bool { viewing?.animates ?? true }

    var body: some View {
        let chosen = place.projectFolder.flatMap { projectOnScreen($0) }
        SettingsPageBody {
            if model.problems.isEmpty {
                if let chosen {
                    if place.showsProjectActions {
                        if let failure = chosen.model.failure { ProblemLine(text: failure) }
                        ProjectHostNotice(model: chosen.model)
                        ProjectActionsView(
                            savedActions: chosen.row.actions,
                            save: { await chosen.model.saveActions(path: chosen.row.path, actions: $0) }
                        )
                        .id(chosen.row.path)
                    } else if let category = place.projectRefs {
                        ProjectHostNotice(model: chosen.model)
                        ProjectRefsView(
                            model: chosen.model.refs(of: chosen.row.path), category: category, local: chosen.model.hostIsHere,
                            open: { go(.project(chosen.row.path, host: place.projectHost, refs: $0)) }
                        )
                        .id(chosen.row.path + category.rawValue)
                    } else {
                        projectScreen(chosen)
                    }
                } else {
                    if let failure = model.failure { ProblemLine(text: failure) }
                    list
                }
            } else {
                problems
            }
        }
        .preference(key: SettingsFootKey.self, value: chosen.flatMap(foot))
        .preference(key: SettingsTitleKey.self, value: chosen.map { title(of: $0.row) })
        .sheet(item: $adding.asHost, onDismiss: { model.clearFailure() }) { host in
            AddProjectSheet(mode: .settings, settingsHost: host.id, openProject: { go(.project($0, host: host.id == ServerChoice.thisMacID ? nil : host.id)) })
                .themed()
        }
        .sheet(item: $movingClones.asHost) { host in
            if let model = others.existing(forHost: host.id) {
                HostFolderSheet(model: model, purpose: .projectsFolder, start: model.projectsPath) { folder in Task { await model.changeProjectsFolder(to: folder) } }.themed()
            }
        }
        // the file is another process's too: the list follows it while someone can see the page
        .task(id: seen) { if seen { await model.follow() } }
        // and so are the other hosts, from the second one on, less often than This Mac
        .task(id: seen) { if seen { await followHosts() } }
        // a refusal or a failed write belongs to the screen it happened on, not to the one the person goes to next
        .onChange(of: place) { model.clearFailure() }
    }

    // MARK: the list

    /// What each host said, This Mac first and then each server added, each through the model of its own (`ProjectsHostsModel`) and with the last activity of the sessions the app reads from that host.
    private func reads() -> [ProjectsHostRead] {
        serverRowsNow().map { host in
            guard let hostModel = others.existing(forHost: host.id) else { return ProjectsHostRead(host: host, rows: [], reading: true, loaded: false) }
            let own = sessions.filter { $0.host == host.id }
            let rows = projectsWithDisk(projectsWithLastActive(hostModel.rows + hostModel.cloneRows, sessions: own, home: hostModel.home), figures: hostModel.disk, home: hostModel.home)
            return ProjectsHostRead(
                host: host, rows: rows, problem: hostModel.hostProblem, reading: others.reading.contains(host.id) || hostModel.loaded == false, loaded: hostModel.loaded,
                knowsActivity: AllSessions.shared.host(host.id)?.read == true)
        }
    }

    /// The hosts as the host menu has them: This Mac first, then each server added, with what each last said.
    private func serverRowsNow() -> [ServerRow] {
        let local = ServerStatusModel.shared
        return serverRows(choices: HostConnections.shared.showing(ServerRegistry.shared.choices), thisMac: (local.status, local.version), reach: RemoteHostsModel.shared.reach)
    }

    /// The model of the host a section is of.
    private func model(of section: ProjectHostSection) -> ProjectsModel? { others.existing(forHost: section.id) }

    @ViewBuilder private var list: some View {
        let reads = shown.value(seen: seen, reads)
        let everything = projectHostSections(reads)
        let nothingAtAll = everything.allSatisfy { $0.state == .empty }
        let sections = projectHostSections(reads, query: query)
        let now = Date()
        Group {
            if nothingAtAll {
                SettingsGroup(title: "") {
                    EmptyStateView(
                        icon: .folder, title: Copy.projectsNoneYet(), line: Copy.projectsNoneYetLine(),
                        action: (title: Copy.projectsAddProject(), run: { adding = ServerChoice.thisMacID }), actionIcon: .folderPlus, actionStyle: .glass
                    )
                    .frame(minHeight: 260)
                }
            } else {
                // the search is the glass field of the Providers page, in a card-less group so it rests on the panel
                SettingsGroup(title: "", card: false) { GlassSearchField(text: $query, prompt: Copy.projectsSearch()) }
                ForEach(sections) { section in hostGroup(section, several: sections.count > 1, now: now) }
            }
        }
        // Add project is the toolbar's, while the list has projects (the empty page has its own, the big one in its middle)
        .onAppear { publishAdd(nothingAtAll) }
        .onChange(of: nothingAtAll) { _, empty in publishAdd(empty) }
        .onDisappear { headerAction?.clear(owner) }
    }

    /// One host's projects as a card, and its last row says where its clones go. With several hosts the group has the host's icon and name over it, and at its right a spinner while it is read the
    /// first time, its count or its state after; with one it has no title, as the page was before there were hosts. A host read for the first time is skeleton rows, and the rows come in
    /// when it answers, each host as it does; a host read again keeps its rows and says Updating.
    private func hostGroup(_ section: ProjectHostSection, several: Bool, now: Date) -> some View {
        SettingsGroup(id: section.id, title: several ? section.title : "", accessory: {
            if several {
                hostStatus(section)
                // the toolbar's adds to This Mac, and an empty host has its own button
                if section.isLocal == false, section.state == .rows { IconButton(icon: .folderPlus, name: Copy.projectsAddProject()) { adding = section.id } }
            }
        }) {
            sectionBody(section, now: now)
            cloneFooter(section)
        }
        .icon(several ? hostIconImage(section.icon, side: 13, theme: theme) : nil)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: section.state)
    }

    @ViewBuilder private func sectionBody(_ section: ProjectHostSection, now: Date) -> some View {
        switch section.state {
        case .loading:
            ForEach(0..<(section.isLocal ? 3 : 2), id: \.self) { index in
                SkeletonRow(variant: index).overlay(alignment: .top) { if index > 0 { SettingsDivider() } }
            }
        case .rows:
            ForEach(Array(section.rows.enumerated()), id: \.element.id) { index, row in
                projectRow(row, in: section, now: now, divider: index > 0)
            }
            .transition(.opacity)
        case .unreachable:
            EmptyStateView(
                icon: .cloudOff, title: Copy.serversReachUnreachable(), line: Copy.projectsHostDown(),
                action: section.isRemote ? (title: Copy.projectsHostView(), run: { go(SettingsPlace(.servers)) }) : nil, size: .compact, tint: .red)
        case .problem:
            EmptyStateView(
                icon: .cloudWarning, title: Copy.projectsHostProblemTitle(), line: section.line ?? "",
                action: section.isRemote ? (title: Copy.projectsHostView(), run: { go(SettingsPlace(.servers)) }) : nil, size: .compact, tint: .orange)
        case .empty:
            EmptyStateView(
                icon: .folder, title: Copy.projectsHostEmpty(), line: Copy.projectsHostEmptyLine(),
                action: (title: Copy.projectsAddProject(), run: { adding = section.id }), actionIcon: .folderPlus, size: .compact)
        case .noMatch:
            EmptyStateView(
                icon: .search, title: Copy.projectsNothingMatches(), line: Copy.projectsNothingMatchesLine(),
                action: (title: Copy.projectsClearSearch(), run: { query = "" }), size: .compact)
        }
    }

    /// Where a host's clones go, as the last row of its card: only once the host has answered with projects or none.
    @ViewBuilder private func cloneFooter(_ section: ProjectHostSection) -> some View {
        switch section.state {
        case .rows, .empty:
            if let model = model(of: section), model.projectsPath.isEmpty == false { cloneDestinationRow(section, model) }
        default: EmptyView()
        }
    }

    /// What the heading says at its right: a spinner and the word while the host is read the first time, else its state dot with its count or state, and Updating beside it while it is read again.
    private func hostStatus(_ section: ProjectHostSection) -> some View {
        HStack(spacing: Tokens.Space.s6) {
            if section.state == .loading {
                ProgressView().controlSize(.mini)
            } else {
                Circle().fill(section.tone.color).frame(width: 7, height: 7).accessibilityHidden(true)
            }
            Text(section.status).scaledFont(11).foregroundStyle(.secondary)
            if section.isUpdating {
                ProgressView().controlSize(.mini)
                Text(Copy.projectsHostUpdating()).scaledFont(11).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func publishAdd(_ empty: Bool) {
        if empty {
            headerAction?.clear(owner)
        } else {
            headerAction?.set(owner, title: Copy.projectsAddProject(), icon: .folderPlus, active: false, help: Copy.projectsAddProject()) { adding = ServerChoice.thisMacID }
        }
    }

    /// Reads the other hosts when the page opens and then every 15 seconds, figures of the disk included (the app's own read of them leaves them to the page while it is open); whether a host answers is what its connection says
    /// (`HostConnections`), so a host that went to sleep says so. After the first read the lists are read again only for a host that does not say when its projects change: the others are read on their notices (`ProjectsHostsModel`).
    private func followHosts() async {
        others.pageOpened()
        defer { others.pageClosed() }
        var opening = true
        while Task.isCancelled == false {
            let choices = HostConnections.shared.showing(ServerRegistry.shared.choices)
            if choices.count > 1 {
                async let thisMac: Void = ServerStatusModel.shared.refresh()
                await others.refresh(choices, immediate: opening)
                await thisMac
            }
            opening = false
            try? await Task.sleep(for: .seconds(15))
        }
    }

    /// A clone that is running or failed: it is not a project yet, so the row has no chevron and cannot be opened. It shows git's progress line, or the
    /// reason the clone failed in orange with a way to dismiss it.
    private func cloneRow(_ row: ProjectRow, _ clone: ProjectClone, in section: ProjectHostSection, divider: Bool) -> some View {
        let failed = clone.state == .failed
        let chip: AnyView? = switch clone.state {
        case .cloning: AnyView(Badge(Copy.projectsCloningChip(), tone: .accent))
        case .failed: AnyView(Badge(Copy.projectsFailedChip(), tone: .warning))
        case .alreadyProject: nil // only an answer of `cloneProject`, never listed
        }
        return SettingsTabRow(
            title: row.name, detail: failed ? "" : row.line(), first: divider == false, problem: failed ? row.line() : nil, wrapsDetail: failed,
            leading: AnyView(ProjectIcon(tile: row.tile, solid: true)), titleAccessory: chip
        ) {
            if failed {
                Button(Copy.projectsDismiss()) { Task { await model(of: section)?.dismissClone(clone.repo) } }
                    .buttonStyle(CarrierButtonStyle())
                    .accessibilityLabel(Copy.projectsDismissClone(repo: clone.repo))
            }
        }
    }

    @ViewBuilder private func projectRow(_ row: ProjectRow, in section: ProjectHostSection, now: Date, divider: Bool) -> some View {
        if let clone = row.clone {
            cloneRow(row, clone, in: section, divider: divider)
        } else {
            openableRow(row, in: section, now: now, divider: divider)
        }
    }

    /// A project: its tile; its name with its tags and what is wrong with its folder as chips; when a session last worked in it and what it takes on disk; and its repository and path.
    private func openableRow(_ row: ProjectRow, in section: ProjectHostSection, now: Date, divider: Bool) -> some View {
        let host = model(of: section)
        let place = [row.repo, abbreviatedSheetPath(row.path, home: host?.home ?? "")].compactMap { $0 }.joined(separator: " · ")
        let chips = HStack(spacing: Tokens.Space.s6) {
            ForEach(row.tags, id: \.self) { tag in Badge(tag, tone: .neutral) }
            if let status = row.status.text() { Badge(status, tone: .warning) }
            if row.hidden { Badge(Copy.projectsHidden(), tone: .neutral) }
        }
        return NavigationRow(
            title: row.name, detail: row.meta(now: now, knowsActivity: section.knowsActivity), leading: ProjectIcon(tile: row.tile, images: host?.iconImages, solid: true),
            first: divider == false, note: place, titleAccessory: AnyView(chips), action: { open(row, in: section) }
        ) {
            if row.pinned { Glyph(.pinFilled, size: 11, label: Copy.projectsPinned()).foregroundStyle(.secondary) }
        }
        .opacity(row.hidden ? 0.55 : 1)
    }

    /// Where the clones and the new projects of a host go: the last row of its card. Change… is a folder panel on This Mac and the folders of the host on another one.
    private func cloneDestinationRow(_ section: ProjectHostSection, _ host: ProjectsModel) -> some View {
        SettingsTabRow(
            title: Copy.projectsClonesGoTo(), detail: Copy.projectsChangeHelp(), note: abbreviatedSheetPath(host.projectsPath, home: host.home),
            problem: host.projectsFolderProblem
        ) {
            Button(Copy.projectsChange()) { if section.isLocal { changeProjectsFolder(of: host) } else { movingClones = section.id } }
                .buttonStyle(CarrierButtonStyle())
        }
    }

    /// The system's folder panel for changing where new clones and new projects of `host` go (`projectsFolder` in `sessions.json`).
    private func changeProjectsFolder(of host: ProjectsModel) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: host.projectsPath)
        panel.prompt = Copy.projectsChoose()
        if panel.runModal() == .OK, let url = panel.url {
            Task { await host.changeProjectsFolder(to: url.path) }
        }
    }

    /// A project opens on the model of its own host, the one the list read it through (This Mac's has no host in its place).
    private func open(_ row: ProjectRow, in section: ProjectHostSection) {
        go(.project(row.path, host: section.isLocal ? nil : section.id))
    }

    /// A project of the host the current page is on (a project just added on This Mac, or one that Locate… moved).
    private func open(_ path: String) { go(.project(path, host: place.projectHost)) }

    // MARK: a project

    /// The bar of what is picked and the word at the end of a removal, on a git project's page and its screens of worktrees and branches.
    private func foot(_ chosen: (row: ProjectRow, model: ProjectsModel, host: ProjectDetailHost, answered: Bool)) -> SettingsFoot? {
        guard chosen.answered, place.showsProjectActions == false, ProjectPage(for: chosen.row).git else { return nil }
        return SettingsFoot(
            id: [chosen.host.server.id, chosen.row.path, place.projectRefs?.rawValue ?? ""].joined(separator: "\n"),
            view: AnyView(ProjectRefsOverlay(model: chosen.model.refs(of: chosen.row.path), scope: place.projectRefs)))
    }

    /// What the page of the project at `folder` shows: its row, the model of the host it is on and that host's row. The row is the host's last answer; a host that does not answer and
    /// never said gives a row made from the folder, so its page is the notice and the header; nil when the project is not there (the list shows instead).
    private func projectOnScreen(_ folder: String) -> (row: ProjectRow, model: ProjectsModel, host: ProjectDetailHost, answered: Bool)? {
        let hosts = serverRowsNow()
        guard let server = hosts.first(where: { $0.id == (place.projectHost ?? ServerChoice.thisMacID) }) else { return nil }
        let hostModel = others.model(for: server.choice)
        let host = ProjectDetailHost(server: server, view: { go(SettingsPlace(.servers)) })
        if let row = hostModel.rows.first(where: { $0.path == folder }) { return (row, hostModel, host, true) }
        guard host.isDown else { return nil }
        return (ProjectRow(path: folder, name: projectFolderName(folder), repo: nil), hostModel, host, false)
    }

    @ViewBuilder private func projectScreen(_ chosen: (row: ProjectRow, model: ProjectsModel, host: ProjectDetailHost, answered: Bool)) -> some View {
        if let failure = chosen.model.failure { ProblemLine(text: failure) }
        ProjectDetailView(
            row: chosen.row, model: chosen.model, host: chosen.host, answered: chosen.answered, state: state,
            openActions: { go(.project(chosen.row.path, host: place.projectHost, actions: true)) },
            openRefs: { go(.project(chosen.row.path, host: place.projectHost, refs: $0)) }, close: { go(SettingsPlace(.projects)) }, moved: open
        ).id(chosen.row.path)
    }

    private func title(of row: ProjectRow) -> SettingsTitle {
        if place.showsProjectActions { return SettingsTitle(text: Copy.projectsActionsTitle(), subtitle: row.name) }
        if let category = place.projectRefs { return SettingsTitle(text: category.title(), subtitle: row.name) }
        return SettingsTitle(text: row.name, subtitle: row.line())
    }

    // MARK: a file that does not match

    private var problems: some View {
        SettingsGroup(title: "", footer: Copy.projectsProblemsFooter()) {
            VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                ForEach(Array(model.problems.enumerated()), id: \.offset) { _, problem in ProblemLine(text: problem.text()) }
            }
            .padding(.vertical, Tokens.Space.s10).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// A host by its id, for a sheet that is of one.
private struct SheetHost: Identifiable { let id: String }

private extension Binding where Value == String? {
    var asHost: Binding<SheetHost?> { Binding<SheetHost?>(get: { wrappedValue.map(SheetHost.init) }, set: { wrappedValue = $0?.id }) }
}
