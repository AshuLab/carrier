import AppKit
import CarrierCore
import CarrierUI
import SwiftUI
import UniformTypeIdentifiers

extension ProjectsModel {
    /// The app's one reading of the host's projects: the Projects page edits them and the sidebar, the lists and the cards draw from it.
    static let shared = ProjectsModel(host: SessionsClient(configLauncher: .app))
}

/// The Projects page of Settings (docs/specs/projects.md): the person's projects, one row each, and Add project, which takes a folder of the Mac. A row opens
/// the project as a screen of its own, a place of the window's history (‹ ›) named by its path, and Actions opens its actions screen. The rows are
/// `ProjectsModel`'s, which follows `projects.json`; the page has no automated test of its own.
struct ProjectsTabView: View {
    @Environment(\.pieceTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.settingsHeaderAction) private var headerAction
    @State private var owner = UUID()
    let place: SettingsPlace
    let go: (SettingsPlace) -> Void
    var sessions: [SessionRow] = []
    /// What the Carrier switch of a project needs to say when a change applies (the Repos page's inputs).
    var state: ConnectionState?
    var canReload = false
    private let model = ProjectsModel.shared
    /// The engine config's repos as the file is when the page opens (and after a change of the switch); nil when it cannot be read.
    @State private var watchedRepos: [String]?
    @State private var query = ""
    @State private var sort: ProjectSortKey = .name
    @State private var adding = false
    /// Counts the times the host in use changed from this page, so the sections are drawn again.
    @State private var hostEpoch = 0
    private let others = ProjectsHostsModel.shared

    static let actionsPath = "actions"

    private var showingActions: Bool { place.path.count > 1 && place.path[1] == Self.actionsPath }

    var body: some View {
        let chosen = place.path.first.flatMap { path in model.rows.first { $0.path == path } }
        SettingsPageBody {
            if model.problems.isEmpty {
                if let chosen {
                    if showingActions {
                        if let failure = model.failure { ProblemLine(text: failure) }
                        ProjectActionsView(
                            savedActions: chosen.actions,
                            save: { await model.saveActions(path: chosen.path, actions: $0) }
                        )
                        .id(chosen.path)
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
        .preference(key: SettingsTitleKey.self, value: chosen.map {
            showingActions ? SettingsTitle(text: Copy.projectsActionsTitle(), subtitle: $0.name) : SettingsTitle(text: $0.name, subtitle: $0.line())
        })
        .sheet(isPresented: $adding, onDismiss: { model.clearFailure() }) {
            AddProjectSheet(
                mode: .settings,
                model: model,
                openProject: open
            )
            .themed()
        }
        // the file is another process's too: the list follows it while the page is open
        .task { await model.follow() }
        // and so are the other hosts, from the second one on, less often than the one in use
        .task { await followHosts() }
        // the engine config is read when the page opens and when a project's page does, so the switch shows the file as it is then
        .onAppear(perform: loadWatched)
        // a refusal or a failed write belongs to the screen it happened on, not to the one the person goes to next
        .onChange(of: place) { loadWatched(); model.clearFailure() }
    }

    private func loadWatched() {
        watchedRepos = watchedRepoNames()
    }

    // MARK: the list

    /// What each host said, This Mac first and then each server added: the host in use through `ProjectsModel.shared` (with the sessions' last activity and the clones it runs), the others
    /// through a model of their own, whose last activity is not known (the sessions are the app's, from the host in use).
    private func reads() -> [ProjectsHostRead] {
        let local = ServerStatusModel.shared
        let hosts = serverRows(
            choices: ServerRegistry.shared.choices, active: ServerRegistry.shared.active, thisMac: (local.status, local.version), reach: RemoteHostsModel.shared.reach)
        return hosts.map { host in
            if host.isChosen {
                let rows = projectsWithDisk(projectsWithLastActive(model.rows + model.cloneRows, sessions: sessions, home: model.home), figures: model.disk, home: model.home)
                return ProjectsHostRead(host: host, rows: rows, problem: model.hostProblem, reading: model.loaded == false, loaded: model.loaded)
            }
            guard let other = others.models[host.id] else { return ProjectsHostRead(host: host, rows: [], reading: true, loaded: false) }
            return ProjectsHostRead(
                host: host, rows: projectsWithDisk(other.rows, figures: other.disk, home: other.home), problem: other.hostProblem,
                reading: others.reading.contains(host.id) || other.loaded == false, loaded: other.loaded)
        }
    }

    /// The model of the host a section is of: the one in use is the page's.
    private func model(of section: ProjectHostSection) -> ProjectsModel? { section.isInUse ? model : others.models[section.id] }

    @ViewBuilder private var list: some View {
        let _ = hostEpoch
        let reads = reads()
        let everything = projectHostSections(reads)
        let nothingAtAll = everything.allSatisfy { $0.state == .empty }
        let sections = projectHostSections(reads, query: query, order: sort.order)
        let now = Date()
        Group {
            if nothingAtAll {
                SettingsGroup(title: "") {
                    EmptyStateView(
                        icon: .folder, title: Copy.projectsNoneYet(), line: Copy.projectsNoneYetLine(),
                        action: (title: Copy.projectsAddProject(), run: { adding = true }), actionIcon: .folderPlus, actionStyle: .accentGlass
                    )
                    .frame(minHeight: 260)
                }
            } else {
                // the search is the glass field the Providers page has, with Sort beside it
                SettingsGroup(title: "") {
                    HStack(spacing: Tokens.Space.s10) {
                        TextField("", text: $query, prompt: Text(Copy.projectsSearch()))
                            .accessibilityLabel(Copy.projectsSearch())
                            .settingsField(icon: .search)
                            .writingToolsBehavior(.disabled)
                        HStack(spacing: Tokens.Space.s6) {
                            Text(Copy.projectsSortLabel()).scaledFont(12).foregroundStyle(.secondary)
                            ChoicePopUp(
                                label: Copy.projectsSortLabel(),
                                options: ProjectSortKey.allCases.map { (value: $0, title: $0.title()) },
                                selection: $sort
                            )
                        }
                    }
                }
                ForEach(sections) { section in hostGroup(section, several: sections.count > 1, now: now) }
            }
        }
        // Add project is the toolbar's, while the list has projects (the empty page has its own, the big one in its middle)
        .onAppear { publishAdd(nothingAtAll) }
        .onChange(of: nothingAtAll) { _, empty in publishAdd(empty) }
        .onDisappear { headerAction?.clear(owner) }
    }

    /// One host's projects as a card, and under it where its clones go. With several hosts the group has the host's icon and name over it, and at its right a spinner while it is read the
    /// first time, its count or its state after; with one it has no title, as the page was before there were hosts. A host read for the first time is skeleton rows, and the rows come in
    /// when it answers, each host as it does; a host read again keeps its rows and says Updating.
    private func hostGroup(_ section: ProjectHostSection, several: Bool, now: Date) -> some View {
        SettingsGroup(id: section.id, title: several ? section.title : "", accessory: { if several { hostStatus(section) } }) {
            sectionBody(section, now: now)
        }
        .icon(several ? hostIconImage(section.icon, side: 13, theme: theme) : nil)
        .below { cloneFooter(section) }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: section.state)
    }

    @ViewBuilder private func sectionBody(_ section: ProjectHostSection, now: Date) -> some View {
        switch section.state {
        case .loading:
            ForEach(0..<(section.isInUse ? 3 : 2), id: \.self) { index in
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
                action: section.isRemote ? (title: Copy.projectsHostView(), run: { go(SettingsPlace(.servers)) }) : nil, compact: true, tint: .red)
        case .problem:
            EmptyStateView(
                icon: .cloudWarning, title: Copy.projectsHostProblemTitle(), line: section.line ?? "",
                action: section.isRemote ? (title: Copy.projectsHostView(), run: { go(SettingsPlace(.servers)) }) : nil, compact: true, tint: .orange)
        case .empty:
            EmptyStateView(
                icon: .folder, title: Copy.projectsHostEmpty(), line: Copy.projectsHostEmptyLine(),
                action: (title: Copy.projectsAddProject(), run: { adding = true }), actionIcon: .folderPlus, compact: true)
        case .noMatch:
            EmptyStateView(
                icon: .search, title: Copy.projectsNothingMatches(), line: Copy.projectsNothingMatchesLine(),
                action: (title: Copy.projectsClearSearch(), run: { query = "" }), compact: true)
        }
    }

    /// Where a host's clones go: a bar while it has not said, nothing when it cannot be asked.
    @ViewBuilder private func cloneFooter(_ section: ProjectHostSection) -> some View {
        switch section.state {
        case .unreachable, .problem: EmptyView()
        case .loading: SkeletonBar(width: 260, height: 10).padding(.horizontal, Tokens.Space.s4)
        default:
            if let model = model(of: section), model.projectsPath.isEmpty == false { cloneDestinationLine(section, model) }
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
            headerAction?.set(owner, title: Copy.projectsAddProject(), icon: .folderPlus, active: false, help: Copy.projectsAddProject()) { adding = true }
        }
    }

    /// Reads the other hosts when the page opens and every 15 seconds, and looks at the servers added first, so a host that went to sleep says so.
    private func followHosts() async {
        while Task.isCancelled == false {
            let records = ServerRegistry.shared.choices.compactMap { if case .remote(let record) = $0 { record } else { nil } }
            if records.isEmpty == false {
                // the servers are looked at while the hosts are read, so a host that answers shows its rows without waiting for the one that does not
                let reach = RemoteHostsModel.shared.reach
                async let thisMac: Void = ServerStatusModel.shared.refresh()
                async let looked: Void = RemoteHostsModel.shared.refresh(records)
                await others.refresh(ServerRegistry.shared.choices, inUse: ServerRegistry.shared.active, reach: reach)
                await looked
                await thisMac
            }
            try? await Task.sleep(for: .seconds(15))
        }
    }

    /// A clone that is running or failed: it is not a project yet, so the row has no chevron and cannot be opened. It shows git's progress line, or the
    /// reason the clone failed in orange with a way to dismiss it.
    private func cloneRow(_ row: ProjectRow, _ clone: ProjectClone, divider: Bool) -> some View {
        HStack(spacing: Tokens.Space.s12) {
            ProjectIcon(tile: row.tile)
            VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                HStack(spacing: Tokens.Space.s6) {
                    Text(row.name).fontWeight(.medium).lineLimit(1).truncationMode(.tail)
                    switch clone.state {
                    case .cloning: StatusChip(text: Copy.projectsCloningChip(), tint: theme.accent)
                    case .failed: StatusChip(text: Copy.projectsFailedChip(), tint: .orange)
                    case .alreadyProject: EmptyView() // only an answer of `cloneProject`, never listed
                    }
                }
                Text(row.line())
                    .scaledFont(11).foregroundStyle(clone.state == .failed ? Color.orange : .secondary)
                    .lineLimit(clone.state == .failed ? 3 : 1).truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if clone.state == .failed {
                Button(Copy.projectsDismiss()) { Task { await model.dismissClone(clone.repo) } }
                    .buttonStyle(SecondaryCapsuleButtonStyle())
                    .accessibilityLabel(Copy.projectsDismissClone(repo: clone.repo))
            }
        }
        .padding(.vertical, Tokens.Space.s10).frame(minHeight: 46)
        .overlay(alignment: .top) { if divider { SettingsDivider() } }
    }

    @ViewBuilder private func projectRow(_ row: ProjectRow, in section: ProjectHostSection, now: Date, divider: Bool) -> some View {
        if let clone = row.clone {
            cloneRow(row, clone, divider: divider)
        } else {
            openableRow(row, in: section, now: now, divider: divider)
        }
    }

    /// A project: its tile; its name with its tags and what is wrong with its folder as chips; its repository and path; and when a session last worked in it and what it takes on disk.
    private func openableRow(_ row: ProjectRow, in section: ProjectHostSection, now: Date, divider: Bool) -> some View {
        let host = model(of: section)
        let home = host?.home ?? ""
        let place = [row.repo, abbreviatedSheetPath(row.path, home: home)].compactMap { $0 }.joined(separator: " · ")
        return Button { open(row, in: section) } label: {
            HStack(spacing: Tokens.Space.s12) {
                ProjectIcon(tile: row.tile, imageFolder: host?.carrierFolder ?? "")
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    FlowLayout(spacing: Tokens.Space.s6) {
                        Text(row.name).fontWeight(.medium).lineLimit(1).truncationMode(.tail)
                        ForEach(row.tags, id: \.self) { tag in StatusChip(text: tag, tint: .secondary) }
                        if let status = row.status.text() { StatusChip(text: status, tint: .orange) }
                        if row.hidden { StatusChip(text: Copy.projectsHidden(), tint: .secondary) }
                    }
                    Text(place).scaledFont(11, design: .monospaced).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    Text(row.meta(now: now, knowsActivity: section.knowsActivity)).scaledFont(11.5).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(row.hidden ? 0.55 : 1)
                HStack(spacing: Tokens.Space.s10) {
                    if row.pinned { Glyph(.pinFilled, size: 11, label: Copy.projectsPinned()).foregroundStyle(.secondary) }
                    Glyph(.chevronRight, size: 13, bold: true).foregroundStyle(.tertiary).accessibilityHidden(true)
                }
            }
            .padding(.vertical, Tokens.Space.s10).frame(minHeight: 64)
            .contentShape(Rectangle())
            .overlay(alignment: .top) { if divider { SettingsDivider() } }
        }
        .buttonStyle(.plain)
    }

    /// Where the clones of a host go, under its card. Change… is a folder panel of this Mac, so only This Mac's has it; a server's path is the one it says.
    private func cloneDestinationLine(_ section: ProjectHostSection, _ host: ProjectsModel) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            HStack(spacing: Tokens.Space.s6) {
                Text(Copy.projectsClonesGoTo())
                    .scaledFont(12)
                    .foregroundStyle(.secondary)
                    .fixedSize()
                Text(abbreviatedSheetPath(host.projectsPath, home: host.home))
                    .scaledFont(11.5, design: .monospaced)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .help(host.projectsPath)
                if section.isLocal {
                    Button(Copy.projectsChange()) { changeProjectsFolder(of: host) }
                        .buttonStyle(SecondaryCapsuleButtonStyle())
                        .help(Copy.projectsChangeHelp())
                }
                Spacer(minLength: 0)
            }
            if let problem = host.projectsFolderProblem {
                ProblemLine(text: problem)
            }
        }
        .padding(.horizontal, Tokens.Space.s4)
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

    /// A project of the host in use opens at once. A project of another host makes that host the one in use first (its sessions are shown, as in the project sheet's `openOnOtherHost`)
    /// and opens once the page has read it.
    private func open(_ row: ProjectRow, in section: ProjectHostSection) {
        guard section.isInUse == false else { open(row.path); return }
        guard let choice = ServerRegistry.shared.choices.first(where: { $0.id == section.id }) else { return }
        ServerRegistry.shared.select(choice)
        SessionsClient().refreshSessions(archived: false)
        SessionsHostStarter.shared.checkAtOpen()
        hostEpoch += 1
        let path = row.path
        Task {
            await model.refresh()
            open(path)
        }
    }

    private func open(_ path: String) { go(SettingsPlace(.projects, path: [path])) }

    private func openActions(_ path: String) { go(SettingsPlace(.projects, path: [path, Self.actionsPath])) }

    // MARK: a project

    @ViewBuilder private func projectScreen(_ row: ProjectRow) -> some View {
        if let failure = model.failure { ProblemLine(text: failure) }
        ProjectDetailView(
            row: row, model: model, watchedRepos: watchedRepos, state: state, canReload: canReload, reloadWatched: loadWatched,
            openActions: { openActions(row.path) }, close: { go(SettingsPlace(.projects)) }, moved: open
        ).id(row.path)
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
