import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The Watching page: the repos Carrier takes epics from (the `repos` of This Mac's server's `engine.json`, as `getEngineConfig` says them; their order and summary are
/// `CarrierCore/WatchingList.swift`), each with how its last check went. A row opens the repo's own screen, a place of the window's history: its status,
/// whether Carrier can work in it, who works there and Stop watching. Watch a project picks one of the Projects that have a GitHub origin;
/// Add project… there opens the sheet that chooses where to work. Saved like the Behavior tab: every change
/// is sent to the engine as it is made (`setWatchedRepos`, which writes `engine.json` and makes the engine run on it), and nothing restarts Carrier.
struct WatchingTabView: View {
    private let timeChanges = TimeFormatChanges()
    /// Where the page is: nothing for the list, or the `owner/name` of a repo.
    var place = SettingsPlace(.watching)
    var go: (SettingsPlace) -> Void = { _ in }
    let state: ConnectionState?
    let canReload: Bool
    /// Open Roles: the page of the global roles, which every repo inherits.
    let openRoles: () -> Void
    @ObservedObject private var start = StartController.shared
    @State private var saved: [String] = []
    @State private var draft: [String] = []
    /// nothing to edit: the server does not answer, the file has a problem or there is none
    private var unreadable: Bool { configData == nil }
    /// what the server runs on, for the roles on a repo's page
    private var configData: EngineSettings? { EngineConfigStore.shared.file(host: HostConnections.shared.thisMac.id) }
    /// the host's accounts (`providers`), for the account menus of the roles
    private var providers: HostProviders? { if case .reply(let reply) = AppHealth.providers.outcome { reply } else { nil } }
    private var accounts: [String] { declaredAccounts(providers) }
    private var icons: [String: String] { accountIcons(providers) }
    @State private var failure: String?
    /// what the engine answered to the last save, from any tab: a refusal means a repo of the list is not in use, whatever the engine can do
    private let reloaded = ReloadStatus.shared
    private let projects = ProjectsModel.thisMac
    private let sender = EngineConfigSender.app
    /// the request in flight; the next one waits for it, so two changes never reach the file out of order
    @State private var saving: Task<Void, Never>?
    /// the repo whose Stop watching was pressed
    @State private var removing: String?
    /// Watch a project's popover
    @State private var picking = false
    /// the sheet that chooses where to work, opened by the popover's Add project…
    @State private var adding = false
    /// the registry of Agent Forge on the server, for the pictures of the roles
    private var bots: ForgeBots { AppHealth.forgeBots }
    @Environment(\.settingsHeaderButtons) private var headerButtons
    @State private var owner = UUID()
    private let doctor = AppHealth.doctor

    private var snapshot: PanelSnapshot? {
        if case .running(let snapshot) = state { return snapshot }
        return nil
    }

    var body: some View {
        let problem = reposProblem(draft)
        let rows = watchingOrder(repoRows(draft: draft, saved: saved, snapshot: snapshot)).map { row in
            var row = row
            row.extras = configData.map { repoRoles(config: $0, repo: row.name) }?.extras ?? .sameAsEverywhere
            return row
        }
        let chosen = place.path.first.flatMap { name in rows.first { $0.name == name } }
        let repoPage = chosen.flatMap { rolesPage(of: $0) }
        let role = place.path.dropFirst().first.flatMap(RoleSlot.init(name:))
        let roleRow = role.flatMap { role in repoPage?.rows.first { $0.slot == role } }
        SettingsPageBody {
            notices
            if let chosen, let roleRow, let page = repoPage {
                roleScreen(chosen, roleRow, page: page)
            } else if let chosen {
                repoScreen(chosen, page: repoPage)
            } else {
                WatchingListScreen(
                    rows: rows, projectName: { project(of: $0)?.name },
                    open: { go(SettingsPlace(.watching, path: [$0.name])) }, watch: { picking = true }
                )
            }
            // the list is written as it changes and says nothing about it, unless it could not, the engine would refuse it or it did not apply it
            if let words = [unreadable ? nil : problem, failure].compactMap({ $0 }).first { SettingsGroup(title: "") { ProblemLine(text: words) } }
            if case .refused? = reloaded.outcome {} else { ReloadNote(reloaded) }
        }
        .buttonStyle(SecondaryCapsuleButtonStyle())
        // nothing to edit until the server gives the file; it is asked again when the page opens, when the app comes forward and when the server says it has one
        .disabled(unreadable)
        .overlay(alignment: .topTrailing) {
            // the popover of Watch a project hangs from the top right of the page, under the toolbar's button
            Color.clear.frame(width: 1, height: 1).popover(isPresented: $picking, arrowEdge: .top) { picker }
        }
        .sheet(isPresented: $adding, onDismiss: { projects.clearFailure() }) {
            // a project made here with a GitHub origin is in `projects.rows` at once, so the picker offers it without the page being opened again
            AddProjectSheet(mode: .settings).themed()
        }
        // a clone started in the sheet ends while the page is open: the picker follows `projects.json`
        .task { await projects.follow() }
        .preference(key: SettingsTitleKey.self, value: title(chosen, roleRow))
        .onAppear {
            load()
            Task { await projects.refresh() }
            publishHeader(rows: rows, repo: chosen, role: roleRow)
        }
        .onChange(of: headerButtonsNow(rows: rows, repo: chosen, role: roleRow).map(\.button)) { publishHeader(rows: rows, repo: chosen, role: roleRow) }
        .onChange(of: place) { publishHeader(rows: rows, repo: chosen, role: roleRow) }
        .onDisappear { headerButtons?.clear(owner) }
        // the doctor runs when the page opens and on Check again, never in the background
        .task { runDoctor() }
        .onChange(of: start.configExists) { load() }
        // a file that is there but unreadable may be fixed in another app: look again when Carrier is back in front (only then, so no edit is lost)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await AppHealth.providers.load() }
            if unreadable { load() }
        }
        .onChange(of: draft) {
            autosave()
        }
        .alert(
            Copy.watchingStopAlert(repo: removing ?? ""),
            isPresented: Binding(get: { removing.map { draft.contains($0) } ?? false }, set: { if $0 == false { removing = nil } })
        ) {
            Button(Copy.watchingCancel(), role: .cancel) { removing = nil }
            Button(Copy.watchingStopTitle(), role: .destructive) {
                if let name = removing { draft.removeAll { $0 == name } }
                removing = nil
                go(SettingsPlace(.watching))
            }
        } message: {
            Text(removing.map { removalText(repoEpics($0, snapshot: snapshot), appliesNow: appliesWhileRunning(state: state, canReload: canReload)) } ?? "")
        }
    }

    // MARK: the toolbar

    /// What the toolbar says: a repo's name, or a role's with the repo and its model under it.
    private func title(_ repo: RepoRow?, _ role: RoleRow?) -> SettingsTitle? {
        guard let repo else { return nil }
        if let role { return SettingsTitle(text: role.title(), subtitle: Copy.watchingRoleSubtitle(repo: repo.name, headline: role.headline())) }
        return SettingsTitle(text: repo.name, subtitle: subtitle(repo))
    }

    /// The pills of the toolbar: the list has Check now and Watch a project…; a repo's screen has Open on GitHub and Check again; a role's has none.
    private func headerButtonsNow(rows: [RepoRow], repo: RepoRow?, role: RoleRow?) -> [(button: SettingsHeaderButton, run: () -> Void)] {
        if role != nil { return [] }
        if let repo {
            let checking = doctor.state == .running
            return [
                (SettingsHeaderButton(title: Copy.watchingOpenOnGitHub(), icon: .externalLink), { if let url = repo.gitHubURL { NSWorkspace.shared.open(url) } }),
                (SettingsHeaderButton(title: Copy.watchingCheckAgain(), icon: .refresh, enabled: checking == false, spinning: checking, help: Copy.watchingCheckAgainHelp()), runDoctor),
            ]
        }
        return (rows.isEmpty ? [] : [(SettingsHeaderButton(title: Copy.watchingCheckNow(), icon: .refresh, enabled: snapshot != nil, help: Copy.watchingCheckNowHelp()), { MenuControls.shared.checkNow() })])
            + [(SettingsHeaderButton(title: Copy.watchingWatchProject(), icon: .plus), { picking = true })]
    }

    private func publishHeader(rows: [RepoRow], repo: RepoRow?, role: RoleRow?) {
        headerButtons?.set(owner, headerButtonsNow(rows: rows, repo: repo, role: role))
    }

    /// What is wrong with the engine before anything else: it is not configured, or it refused the saved file and kept the settings it had, so what was saved
    /// is not in use. Any other answer is the note every page ends with.
    @ViewBuilder private var notices: some View {
        if AppHealth.engineConfig.note() != nil {
            ServerReadNotice(read: AppHealth.engineConfig) { load() }
        } else if unreadable, case .value = AppHealth.engineConfig {
            SettingsGroup(title: "") {
                Label(Copy.lifecycleEngineNotConfigured(), icon: .warningFilled)
                    .scaledFont(12).foregroundStyle(.orange)
            }
        }
        if case .refused(let reason)? = reloaded.outcome {
            SettingsGroup(title: "") { RefusalBannerView(banner: refusalBanner(reason)) { go(SettingsPlace($0)) } }
        }
    }

    /// What the toolbar says under a repo's name.
    private func subtitle(_ row: RepoRow) -> String {
        switch row.health {
        case .error: Copy.watchingSubtitle(which: .attention)
        case .ok: Copy.watchingSubtitle(which: .watching)
        case .unknown: snapshot == nil ? Copy.watchingSubtitle(which: .stopped) : Copy.watchingSubtitle(which: .watching)
        }
    }

    // MARK: Watch a project

    private var picker: some View {
        WatchPicker(choices: watchChoices(projects: projects.rows, watched: draft), images: projects.iconImages) { repo in
            picking = false
            draft.append(repo)
        } addProject: {
            picking = false
            adding = true
        }
    }

    /// The project whose GitHub origin is this repo, when one is.
    private func project(of row: RepoRow) -> ProjectRow? {
        projects.rows.first { $0.clone == nil && $0.repo?.caseInsensitiveCompare(row.name) == .orderedSame }
    }

    // MARK: a repo's screen

    /// Not awaited: the card says it is running.
    private func runDoctor() { runSettingsDoctor() }

    /// A repo's roles as the repo has them: the global ones with its own over them. nil when the file does not read.
    private func rolesPage(of repo: RepoRow) -> RolesPage? {
        guard let configData else { return nil }
        return repoRolesPage(config: configData, accounts: accounts, bots: bots, repo: repo.name)
    }

    /// The extra reviewers that run in the repo: its own list, or Roles'.
    private func reviewers(of repo: RepoRow) -> [RoleRow] {
        guard let configData else { return [] }
        return repoExtraReviewers(config: configData, accounts: accounts, bots: bots, repo: repo.name)
    }

    /// What changes the repo's extra reviewers: each change is sent whole and the file is read again, whether it was saved or refused.
    private func extrasEditor(of repo: RepoRow, profiles: [String]) -> ExtrasEditor? {
        guard let configData else { return nil }
        return ExtrasEditor(
            own: repoOwnEntries(config: configData, repo: repo.name), roles: rolesExtraEntries(config: configData), profiles: profiles, accounts: accounts,
            save: { await saveExtras($0) }, edit: { await editExtras(repo: repo.name, $0) }
        )
    }

    /// The chosen repo's screen. Open on GitHub and Check again are the toolbar's.
    private func repoScreen(_ row: RepoRow, page: RolesPage?) -> some View {
        let owner = project(of: row)
        // `projects.json` may hold `~/…`: the folder is looked at and revealed as the absolute one
        let folder = owner.map { ($0.path as NSString).expandingTildeInPath }
        let status = repoStatus(row, projectFolder: folder, cloneExists: owner?.status == .ready, notLoaded: settingsNote(state: state, canReload: canReload, outcome: reloaded.outcome))
        let roles = configData.map { repoRoles(config: $0, repo: row.name) }
        return RepoScreen(
            row: row, status: status, project: owner?.name,
            checks: repoChecks(repo: row.name, roles: roles?.rows ?? [], doctor: doctor.state), checking: doctor.state == .running,
            roles: page.flatMap { page in
                roles.map { (page: page, own: Set($0.rows.filter(\.isOwn).map { RoleSlot($0.role) }), extras: $0.extras, reviewers: reviewers(of: row)) }
            },
            icons: icons, editor: extrasEditor(of: row, profiles: roles?.profiles ?? []), refusal: refusal,
            openProject: { owner.map { go(SettingsPlace(.projects, path: [$0.path])) } ?? go(SettingsPlace(.projects)) },
            openRole: { openRole($0, in: row, page: page) }, stop: { removing = row.name }
        )
    }

    /// A role of the repo opens its screen there; a Lead reviewer that is off is not a role of the repo (a repo cannot turn it on), so it opens Roles', where the switch is.
    private func openRole(_ slot: RoleSlot, in repo: RepoRow, page: RolesPage?) {
        let off = page?.rows.first { $0.slot == slot }?.off == true
        go(off ? SettingsPlace(.roles, path: [slot.name]) : SettingsPlace(.watching, path: [repo.name, slot.name]))
    }

    /// A role's screen in the repo.
    @ViewBuilder private func roleScreen(_ repo: RepoRow, _ row: RoleRow, page: RolesPage) -> some View {
        if let role = row.role, let roles = configData.map({ repoRoles(config: $0, repo: repo.name) }), let mine = roles.rows.first(where: { $0.role == role }) {
            RepoRoleScreen(
                row: row, mine: mine, page: page, profiles: roles.profiles, accounts: accounts, icons: icons,
                save: { await saveRole($0, role: role, repo: repo.name) }, open: { openRole($0, in: repo, page: page) }
            )
            .id("\(repo.name)/\(row.id)")
        }
    }

    private var refusal: String? {
        if case .refused(let reason) = doctor.state { return Copy.watchingDoctorRefused(reason: reason) }
        return nil
    }

    /// Sends the role (`editRepoRole`), then shows what the server says the file holds now and asks the doctor, whose reason is shown when the engine refuses what was written.
    private func saveRole(_ fields: RoleFields?, role: AgentRole, repo: String) async -> RoleSave {
        let result = await saveToEngine(.repoRole(repo: repo, role: role, fields: fields))
        if result == .saved {
            failure = nil
            adopt()
            runDoctor()
        }
        return result
    }

    /// Sends the repo's list (`setRepoExtraReviewers`), then shows what the server says the file holds now and asks the doctor, whose reason is shown when the engine refuses what was written.
    private func saveExtras(_ change: EngineConfigChange) async -> RoleSave {
        let result = await saveToEngine(change)
        adopt()
        if result == .saved {
            failure = nil
            runDoctor()
        }
        return result
    }

    /// Sends the repo's list as `change` makes it from the file as it is when the request's turn comes (`EngineConfigQueue`), then reads the file back and asks the doctor like `saveExtras`.
    private func editExtras(repo: String, _ change: @escaping @MainActor (RepoOwnList) -> RepoOwnList?) async -> RoleSave? {
        let result = await saveToEngine(building: {
            // the server's answer after the saves before this one: the sender asks `getEngineConfig` before each save answers
            let entries = EngineConfigStore.shared.file(host: HostConnections.shared.thisMac.id).map { repoOwnEntries(config: $0, repo: repo) } ?? []
            return change(RepoOwnList(entries))?.request(repo: repo)
        })
        guard let result else { return nil }
        adopt()
        if result == .saved {
            failure = nil
            runDoctor()
        }
        return result
    }

    /// Asks the server for the file, the registry and the accounts, and shows what it says.
    private func load() {
        Task {
            await AppHealth.readEngineConfig()
            await AppHealth.readForgeAgents()
            await AppHealth.providers.load()
            adopt()
        }
    }

    /// The list of the page is the server's, as last asked.
    private func adopt() {
        guard let configData else {
            saved = []
            draft = []
            failure = nil
            return
        }
        saved = configData.repoNames
        draft = saved
    }

    /// Asks the engine for the list as it is now, after the request before it; false, with the reason shown, when it was refused or could not be asked.
    private func write(_ names: [String]) async -> Bool {
        let result = await saveEngineConfig(.watchedRepos(names), send: sender.send, status: reloaded)
        failure = result.problem
        if result == .saved { saved = names }
        return result == .saved
    }

    /// Sends the list as soon as it changes, when the engine would accept it.
    private func autosave() {
        guard unreadable == false, draft != saved, reposProblem(draft) == nil else { return }
        let names = draft, before = saving
        saving = Task {
            await before?.value
            _ = await write(names)
        }
    }
}
