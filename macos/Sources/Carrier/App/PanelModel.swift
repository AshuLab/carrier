import AppKit
import Observation
import CarrierCore
import SwiftUI

/// What the window shows: nil until the first answer from Carrier.
@Observable final class PanelModel {
    var state: ConnectionState? {
        // an epic that stops on a usage limit has used up a quota: the Usage page's numbers are asked again
        didSet {
            // counts what the window is handed: a clock that moved is one more
            Signposts.render.emitEvent("panel state")
            if usageLimitEntered(from: oldValue, to: state) { MainActor.assumeIsolated { _ = AppUsage.refresher.limitHit() } }
        }
    }
    let shell = WindowShell(open: SidebarStore().open)
    let epics = EpicStore()
    /// Archive, restore and delete; `startMonitor` makes the lists read again after each.
    let actions: SessionActions = {
        let actions = SessionActions(hosts: { HostConnections.shared.client(for: $0) })
        actions.confirmSessionRemoval = { kind, keys in
            guard let store = CarrierTerminalStore.sharedIfInitialized,
                  let question = await store.pendingConfirmation(
                      for: .owners(keys.map { .session($0) }),
                      removalKind: kind
                  )
            else {
                return true
            }
            return ask(question)
        }
        actions.didRemoveSession = { key in
            CarrierTerminalStore.sharedIfInitialized?.forceCloseAll(for: .session(key))
        }
        actions.forgetDeletedSessions(in: .userDefaults)
        return actions
    }()
    /// Keeps the session cache with the sessions lists; none when the app has no cache folder (`SessionCache.appRoot`).
    let cacheKeeper = SessionCache.appRoot.map { SessionCacheKeeper(root: $0) }
    /// Keeps the events of the sessions that work in the background in the cache, with no view of them open.
    let cacheFollower = SessionCache.appRoot.map { root in SessionCacheFollower(root: root) { HostConnections.shared.host(for: $0) } }
    /// The file explorer of each session: what it has read, and how it was left (`ExplorerMemory`).
    let files = MainActor.assumeIsolated { FileExplorers(memory: .userDefaults) { HostConnections.shared.client(for: $0) } }
    init() {
        // the folders of old formats and the leftovers of a cut-short write go once per run, off the main thread
        if let cacheKeeper { Task { await cacheKeeper.sweep() } }
        // after the terminals of the session are closed, the window leaves it if it is the one on screen
        let forgetDeleted = actions.didDeleteSession
        actions.didDeleteSession = { [cacheKeeper] key in
            forgetDeleted(key)
            if let cacheKeeper { Task { await cacheKeeper.deleted(key) } }
        }
        let closeTerminals = actions.didRemoveSession
        actions.didRemoveSession = { [shell, files] key in
            closeTerminals(key)
            MainActor.assumeIsolated { files.forget(key) }
            shell.sessionRemoved(key)
        }
        // New session takes its host from the place the window was at, before any view reads the draft
        MainActor.assumeIsolated { [newSession, shell] in shell.newSessionOpening = { newSession.opened(from: $0) } }
        // ⌥⌘N and the menus: the same as the buttons that start a scratch session
        MainActor.assumeIsolated { [weak self] in self?.shell.scratchRequested = { self?.startScratchSession() } }
        // a row let go by its copy is archived in the lists now
        MainActor.assumeIsolated { flights.onRelease = { [weak self] in self?.refreshUnread() } }
    }

    var collapse = SidebarCollapse()
    /// The rows that fly to the Archive while they leave the sidebar's list.
    let flights = MainActor.assumeIsolated { SessionFlights() }
    /// The wait for the first snooze to come back.
    @ObservationIgnored private var wakeTask: Task<Void, Never>?
    /// The sessions of every host (`AllSessions`), with which of them are unread, and the hosts they come from.
    var sessions = Sessions()
    /// What the sidebar's Filter and the Sessions home's share (docs/adr/server/0078): the same while the app runs, not remembered between launches.
    var filter = SessionFilter()
    /// Each host's list as the host gave it, with the marks its sessions carry (ADR 0103); a host is here once it answered a list.
    @ObservationIgnored private var hostRows: [String: [SessionRow]] = [:]
    @ObservationIgnored @MainActor private lazy var seen = SeenMarks(actions: actions)
    /// Holds the place of the sessions that work, so the lists do not move them with each event of their agents (`WorkingOrder`).
    @ObservationIgnored private var workOrder = WorkingOrder()

    /// Shared undo state for discarded drafts (ADR 0110).
    let draftUndo = MainActor.assumeIsolated { DraftUndo() }

    @MainActor func resumeNewDraft(_ row: NewSessionDraftRow) {
        if shell.selection == .newSession, newSession.savedDraftId != row.record.id {
            newSession.saveAndBlank()
        }
        Task {
            await newSession.resumeDraft(row)
            if shell.selection != .newSession { shell.selection = .newSession }
        }
    }

    @MainActor func discardNewDraft(_ row: NewSessionDraftRow) {
        if shell.selection == .newSession && newSession.savedDraftId == row.record.id { newSession.blank() }
        draftUndo.discardNewDraft(row, actions: actions)
    }

    @MainActor func discardSessionDraft(_ row: SessionRow) {
        draftUndo.discardSessionDraft(row, actions: actions)
    }

    @MainActor func undoDeletedDraft() {
        draftUndo.undo(actions: actions)
    }

    /// A change of one host's sessions (`AllSessions.updates`), on the main thread. A list read in full says which of that host's sessions are gone, and the terminals of those go. The rows of every host
    /// that has answered become the window's.
    @MainActor func adopt(_ change: HostSessions) {
        reconcileKnownSessions(change)
        followCache(change)
        guard change.read else { return }
        hostRows[change.host] = change.rows
        refreshUnread()
    }

    /// The session cache follows the list: a host that is no longer connected took its cache with it, and for one that is, a list read in full says which files go (`SessionCacheKeeper`, off the main thread).
    @MainActor private func followCache(_ change: HostSessions) {
        guard let keeper = cacheKeeper, let follower = cacheFollower else { return }
        if HostConnections.shared.connection(for: change.host) == nil {
            Task {
                await follower.stop(host: change.host)
                await keeper.removed(host: change.host)
            }
        } else {
            Task { await keeper.reconcile(with: change) }
            Task { await follower.adopt(change) }
        }
    }

    /// The window reads how each host stands (a rename, a new icon, a host that stops answering or comes back, one added or removed) and sets the rows again. Called once the app is up.
    @MainActor func followHosts() {
        withObservationTracking { _ = AllSessions.shared.labels } onChange: { [weak self] in
            DispatchQueue.main.async { self?.refreshUnread(); MainActor.assumeIsolated { self?.followHosts() } }
        }
    }

    /// The groups are titled with the projects' names, each session's by the projects of its own host, so a change of any host's projects sets the rows again. Called once the app is up.
    @MainActor func followProjects() {
        withObservationTracking { ProjectsHostsModel.shared.trackRows() } onChange: { [weak self] in
            DispatchQueue.main.async { self?.refreshUnread(); MainActor.assumeIsolated { self?.followProjects() } }
        }
    }

    /// What the terminals still keep of sessions that are gone: for one host, only what a list read in full says (`HostSessions.canPrune`), never a host that does not answer.
    @MainActor
    func reconcileKnownSessions(_ host: HostSessions) {
        guard host.canPrune else { return }
        var known = CarrierTerminalStore.lastKnownSessions ?? KnownSessions()
        known.record(Set(host.rows.map(\.id)), host: host.host)
        CarrierTerminalStore.lastKnownSessions = known
        CarrierTerminalStore.sharedIfInitialized?.reconcileKnownSessions(host)
    }

    /// Sets the rows again: when the list changes, when the open session does and when a mark is made. The session on screen is seen as it moves. The marks are the servers' (ADR 0103): a snooze that
    /// stopped holding (its time passed, its session began to work or was archived) leaves the row now, and a `seen` the server is owed is asked.
    func refreshUnread() {
        let labels = MainActor.assumeIsolated { AllSessions.shared.labels }
        // a host that left the registry takes its rows with it
        let held = hostRows.filter { entry in labels.contains { $0.id == entry.key } }
        if held.count != hostRows.count { hostRows = held }
        // before a host answered a list there is nothing to show
        guard hostRows.isEmpty == false else { return }
        // This Mac's rows first, then the registry's order
        let listed = labels.flatMap { hostRows[$0.id] ?? [] }
        var rows = MainActor.assumeIsolated { retitled(listed, projects: { ProjectsHostsModel.shared.rows(ofHost: $0) }) }
        var viewing: SessionKey?
        if case .session(let key) = shell.selection { viewing = key }
        if let viewing, let at = rows.firstIndex(where: { $0.key == viewing }) { rows[at].unread = false }
        sendOwedSeen(rows, viewing: viewing)
        workOrder.apply(to: &rows)
        // a session the person just archived is drawn archived before the host's list says so
        actions.settle(listed)
        let leaving = actions.archiving
        var selected: SessionKey?
        if case .session(let key) = shell.selection { selected = key }
        let hostArchived = Set(rows.filter(\.archived).map(\.key))
        MainActor.assumeIsolated { flights.cancelRefused(leaving: leaving, hostArchived: hostArchived) }
        // the snoozes that still hold: one ends at its time, when its session is archived and when it begins to work or wait
        let now = Date()
        let active = activeSnoozes(rows, now: now)
        MainActor.assumeIsolated { flights.cancelSnoozes(keeping: Set(active.keys)) }
        for index in rows.indices {
            let id = rows[index].key
            // cut short before its time: the server is told, or the session would be put off again when it stops
            if let until = rows[index].snoozedUntil, until > now, active[id] == nil, rows[index].stale == false { endSnooze(id) }
            rows[index].snoozedUntil = active[id]
            if leaving.contains(id) {
                // the row that was in the list, before it is drawn archived: its copy shrinks where it stood
                if rows[index].archived == false, let was = sessions.rows.first(where: { $0.key == id }), was.archived == false {
                    MainActor.assumeIsolated { flights.fly(was, to: .archive, selected: selected == id) }
                }
                rows[index].archived = true
            } else if rows[index].snoozedUntil != nil, rows[index].archived == false, let was = sessions.rows.first(where: { $0.key == id }), was.listed {
                // the same for a row put off for later
                MainActor.assumeIsolated { flights.fly(was, to: .snoozed, selected: selected == id) }
            }
            // while its copy shrinks the row stays as it was, whatever the host says by now, so the ones under it do not move yet
            if MainActor.assumeIsolated({ flights.holds(id) }) {
                rows[index].archived = false
                rows[index].snoozedUntil = nil
            }
        }
        scheduleWake(active.values.min())
        if sessions.rows != rows { sessions.rows = rows }
        if sessions.hosts != labels { sessions.hosts = labels }
        // a host ticked in the filter that is gone, or the only one left, means nothing now
        let kept = filter.keeping(hosts: labels)
        if filter != kept { filter = kept }
    }

    /// The lists are read again when the first snooze comes back (and once more a moment after, so a clock a little behind does not miss it).
    private func scheduleWake(_ next: Date?) {
        wakeTask?.cancel()
        guard let next else { return }
        wakeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(max(1, next.timeIntervalSinceNow) + 0.5))
            guard Task.isCancelled == false else { return }
            self?.refreshUnread()
        }
    }

    /// Mark as unread or as read, from a session's menu. The session open on screen is seen as it moves, so its menu does not offer it. Unread is the epoch: the server keeps it for every client.
    func setUnread(_ key: SessionKey, _ unread: Bool) {
        guard let row = hostRows[key.host]?.first(where: { $0.key == key }) else { return }
        let at = unread ? Date(timeIntervalSince1970: 0) : row.updatedAt
        MainActor.assumeIsolated { seen.marked(key, at: at) }
        mark(.seen(at), of: row) { await $0.seen(key, at: at) }
    }

    /// Pin or unpin, from a session's menu and its buttons.
    func pin(_ key: SessionKey, _ pinned: Bool) {
        guard let row = hostRows[key.host]?.first(where: { $0.key == key }) else { return }
        mark(.pinned(pinned), of: row) { await $0.pin(key, pinned) }
    }

    /// Snooze until a time, or bring the session back with nil. A time that is not in the future cannot hold (`activeSnoozes` would drop it at once and the row would never leave), so it is refused.
    func snooze(_ key: SessionKey, until date: Date?) {
        guard let row = hostRows[key.host]?.first(where: { $0.key == key }) else { return }
        if let date, date <= Date() { return }
        mark(.snoozed(date), of: row) { await $0.snooze(key, until: date) }
    }

    /// A person's mark shows on the row at once and goes to the session's server; the server's change notice then brings the same. What the server refuses (a server older than the app does not know the
    /// request) is told in words and the row goes back as it was.
    private func mark(_ mark: SessionMark, of row: SessionRow, _ send: @escaping (SessionActions) async -> String?) {
        show(mark, on: row.key)
        let before: SessionMark = switch mark {
        case .pinned: .pinned(row.pinned)
        case .snoozed: .snoozed(row.snoozedUntil)
        case .seen: .seen(row.seenAt)
        }
        Task { @MainActor [weak self, actions] in
            guard let refusal = await send(actions) else { return }
            self?.show(before, on: row.key)
            tell(refusal)
        }
    }

    /// Changes the row as held, as the server will: nothing else is asked.
    private func show(_ mark: SessionMark, on key: SessionKey, redraw: Bool = true) {
        guard let at = hostRows[key.host]?.firstIndex(where: { $0.key == key }) else { return }
        hostRows[key.host]?[at].apply(mark)
        if redraw { refreshUnread() }
    }

    /// A snooze that stopped before its time is brought back on the server too. Not told when it fails: the row is shown back already, and the next list says what the server holds.
    private func endSnooze(_ key: SessionKey) {
        show(.snoozed(nil), on: key, redraw: false)
        Task { [actions] in _ = await actions.snooze(key, until: nil) }
    }

    /// The `seen` the servers are owed (`seenToSend`): not the person's doing, so a refusal is not told.
    private func sendOwedSeen(_ rows: [SessionRow], viewing: SessionKey?, leaving: SessionKey? = nil) {
        for (key, at) in MainActor.assumeIsolated({ seen.send(rows, viewing: viewing, leaving: leaving) }) { show(.seen(at), on: key, redraw: false) }
    }

    /// New session on a branch, from a session's menu: the draft opens in the project, with a worktree cut from the branch when one is given.
    @MainActor func startNewSession(in base: String, host: String, branch: String?) {
        newSession.start(in: base, host: host, branch: branch)
        shell.selection = .newSession
    }

    /// A way into Scratch: the draft opens on `host` (nil: the host the rule picks, that of the open session first) with Scratch chosen, when that host answers and has scratch sessions; nothing otherwise.
    @MainActor func startScratchSession(on host: String? = nil) {
        guard let id = host ?? newSession.scratchHost(preferring: selectedHost(shell.selection)), newSession.startScratch(on: id) else { return }
        shell.selection = .newSession
    }

    /// What the views that draw a way into Scratch are given.
    @MainActor var scratchStart: ScratchStart {
        ScratchStart(
            available: newSession.scratchHost(preferring: selectedHost(shell.selection)) != nil, offered: { [newSession] in newSession.canStartScratch(on: $0) },
            start: { [weak self] in self?.startScratchSession(on: $0) })
    }

    /// Reply's "Ask in a new session": the draft opens in the session's project, with a worktree cut from the session's branch when it works in one, the words quoted in its box and a tag
    /// of the session in its text, so the new one can read the old one if it needs to (it reads no session that was not named, ADR 0089).
    @MainActor func startNewSession(quoting words: String, from key: SessionKey) {
        guard let row = hostRows[key.host]?.first(where: { $0.key == key }) else { return }
        guard newSession.start(askingAbout: row) else { return }
        shell.selection = .newSession
        newSession.quote = words
        let reference = MessageReference.session(key.id, token: referenceToken(name: row.title, target: key.id, among: newSession.pickedReferences))
        newSession.pickedReferences = newSession.pickedReferences.filter { $0.token != reference.token } + [reference]
        if holdsChip(reference.token, in: newSession.text) == false { newSession.text = reference.token + " " + newSession.text }
    }

    /// The person leaves a session: what it did up to now is seen.
    func leave(_ key: SessionKey) {
        sendOwedSeen(hostRows.values.flatMap { $0 }, viewing: nil, leaving: key)
        refreshUnread()
    }
    /// The draft of a new session; it starts the sessions service when it is not running (#503) before it opens the session.
    // built on the main thread, where the app creates its window
    let newSession = MainActor.assumeIsolated { PanelModel.makeNewSession() }

    /// A draft built the way the app's one is. The palette sends through one of its own: sending blanks a draft, which would wipe a message being written.
    /// The draft names its own host (docs/adr/server/0080): it opens on This Mac and takes its host by `newSessionHost` when New session opens (`opened(from:)`); its client, the projects it matches a folder against, its health and the
    /// id its offers are kept under are all that host's, and the person may change the host in the sheet that chooses where to work.
    @MainActor static func makeNewSession() -> NewSessionModel {
        let thisMac = HostConnections.shared.thisMac
        let hosts = DraftHosts(
            options: { HostConnections.shared.shown.map { DraftHostOption(id: $0.id, answers: $0.reach.answers) } },
            resolve: { draftHost(of: $0) },
            lastUsed: { AppPreferences().lastNewSessionHost },
            remember: { AppPreferences().lastNewSessionHost = $0 },
            scratch: { HostConnections.shared.offers(of: $0)?.scratch ?? false })
        return NewSessionModel(
            host: thisMac.client, hostId: thisMac.id, hostName: thisMac.name, hosts: hosts, offers: .shared, ensureHost: { await ensureHostRuns(thisMac.id) },
            defaults: .shared, projects: .thisMac)
    }

    /// What a draft needs of the host `id`; nil when the app no longer holds it.
    @MainActor private static func draftHost(of id: String) -> DraftHost? {
        guard let connection = HostConnections.shared.connection(for: id) else { return nil }
        return DraftHost(id: id, name: connection.name, client: connection.client, projects: ProjectsHostsModel.shared.model(for: connection.choice), ensure: { await ensureHostRuns(id) })
    }

    /// This Mac's service is started (with an alert in words when `carrier` or `node` is missing); any other host is only asked whether it answers.
    @MainActor private static func ensureHostRuns(_ id: String) async -> Bool {
        await withCheckedContinuation { continuation in SessionsHostStarter.shared.ensureRunning(host: id) { continuation.resume(returning: $0) } }
    }

    /// Return with text in the palette: starts a session in the project with the plan the draft would send; the conversation of the app shows the message.
    @MainActor func startSession(in folder: String, host: String, text: String) async -> PaletteStart {
        let result = await PanelModel.makeNewSession().startSession(in: folder, host: host, text: text)
        if case .started(let key) = result {
            newSession.keep(firstMessage: text.trimmingCharacters(in: .whitespacesAndNewlines), of: key.id)
            NewSessionPrompts.standard.remember(text)
        }
        return result
    }
}
