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
    init() {
        // after the terminals of the session are closed, the window leaves it if it is the one on screen
        let closeTerminals = actions.didRemoveSession
        actions.didRemoveSession = { [shell] key in
            closeTerminals(key)
            shell.sessionRemoved(key)
        }
        // a row let go by its copy is archived in the lists now
        MainActor.assumeIsolated { flights.onRelease = { [weak self] in self?.refreshUnread() } }
        MainActor.assumeIsolated { snoozes.changed = { [weak self] in self?.refreshUnread() } }
    }

    var collapse = SidebarCollapse()
    /// The rows that fly to the Archive while they leave the sidebar's list.
    let flights = MainActor.assumeIsolated { SessionFlights() }
    /// The sessions put off for later, and the wait for the first to come back.
    let snoozes = MainActor.assumeIsolated { SnoozeStore() }
    @ObservationIgnored private var wakeTask: Task<Void, Never>?
    /// The sessions of every host (`AllSessions`), with which of them are unread, and the hosts they come from.
    var sessions = Sessions()
    /// What the sidebar's Filter and the Sessions home's share (docs/adr/server/0078): the same while the app runs, not remembered between launches.
    var filter = SessionFilter()
    /// When the person last saw each session (`SessionSeen`), and each host's list as the host gave it, before `unread`; a host is here once it answered a list.
    @ObservationIgnored private var seen = SessionSeen.stored()
    @ObservationIgnored private var hostRows: [String: [SessionRow]] = [:]
    /// Holds the place of the sessions that work, so the lists do not move them with each event of their agents (`WorkingOrder`).
    @ObservationIgnored private var workOrder = WorkingOrder()

    /// A change of one host's sessions (`AllSessions.updates`), on the main thread. A list read in full says which of that host's sessions are gone, and the terminals of those go. The rows of every host
    /// that has answered become the window's; only a list read in full lets what was seen of its vanished sessions be forgotten, and only for that host.
    @MainActor func adopt(_ change: HostSessions) {
        reconcileKnownSessions(change)
        if change.read, let first = change.rows.first { Task { await actions.learnHost(of: first.key) } }
        guard change.read else { return }
        hostRows[change.host] = change.rows
        refreshUnread(pruning: change.canPrune ? [change.host] : [])
    }

    /// The window reads how each host stands (a rename, a new icon, a host that stops answering or comes back, one added or removed) and sets the rows again. Called once the app is up.
    @MainActor func followHosts() {
        withObservationTracking { _ = AllSessions.shared.labels } onChange: { [weak self] in
            DispatchQueue.main.async { self?.refreshUnread(); MainActor.assumeIsolated { self?.followHosts() } }
        }
    }

    /// The groups are titled with the projects' names, so a change of the projects sets the rows again. Called once the app is up.
    @MainActor func followProjects() {
        withObservationTracking { _ = ProjectsModel.shared.rows } onChange: { [weak self] in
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

    /// Sets `unread` again: when the list changes and when the open session does. The session on screen is seen as it moves. `pruning` are the hosts whose list was just read in full: what was
    /// seen of their vanished sessions is forgotten, and no other host's.
    func refreshUnread(pruning: Set<String> = []) {
        let labels = MainActor.assumeIsolated { AllSessions.shared.labels }
        // a host that left the registry takes its rows with it
        let held = hostRows.filter { entry in labels.contains { $0.id == entry.key } }
        if held.count != hostRows.count { hostRows = held }
        // before a host answered a list there is nothing to compare with: what was seen is neither pruned nor stored
        guard hostRows.isEmpty == false else { return }
        // This Mac's rows first, then the registry's order
        let listed = labels.flatMap { hostRows[$0.id] ?? [] }
        var rows = MainActor.assumeIsolated { retitled(listed, projects: ProjectsModel.shared.rows) }
        var viewing: SessionKey?
        if case .session(let key) = shell.selection { viewing = key }
        if seen.apply(to: &rows, viewing: viewing, pruning: pruning) { seen.store() }
        workOrder.apply(to: &rows)
        // a session the person just archived is drawn archived before the host's list says so
        actions.settle(listed)
        let leaving = actions.archiving
        var selected: SessionKey?
        if case .session(let key) = shell.selection { selected = key }
        let hostArchived = Set(rows.filter(\.archived).map(\.key))
        MainActor.assumeIsolated { flights.cancelRefused(leaving: leaving, hostArchived: hostArchived) }
        // the snoozes that still hold: one ends at its time, when its session is archived and when it begins to work or wait
        let active = MainActor.assumeIsolated { () -> [SessionKey: Date] in
            let active = activeSnoozes(snoozes.entries, rows: rows, now: Date())
            snoozes.settle(active)
            flights.cancelSnoozes(keeping: Set(active.keys))
            return active
        }
        for index in rows.indices {
            let id = rows[index].key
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

    /// Mark as unread or as read, from a session's menu. The session open on screen is seen as it moves, so its menu does not offer it.
    func setUnread(_ key: SessionKey, _ unread: Bool) {
        if unread { seen.markUnread([key]) } else { seen.markSeen(key, in: hostRows[key.host] ?? []) }
        seen.store()
        refreshUnread()
    }

    /// New session on a branch, from a session's menu: the draft opens in the project, with a worktree cut from the branch when one is given.
    @MainActor func startNewSession(in base: String, branch: String?) {
        newSession.start(in: base, branch: branch)
        shell.selection = .newSession
    }

    /// The person leaves a session: what it did up to now is seen.
    func leave(_ key: SessionKey) {
        seen.markSeen(key, in: hostRows[key.host] ?? [])
        refreshUnread()
    }
    /// The draft of a new session; it starts the sessions service when it is not running (#503) before it opens the session.
    // built on the main thread, where the app creates its window
    let newSession = MainActor.assumeIsolated { PanelModel.makeNewSession() }

    /// A draft built the way the app's one is. The palette sends through one of its own: sending blanks a draft, which would wipe a message being written.
    /// The draft is for the server in use, as ever (docs/adr/server/0079): its client and the id its offers are kept under are both the server in use's.
    // step 2: `SessionsClient()` and `inUseId` make the draft go to the server in use; the draft names its host.
    @MainActor static func makeNewSession() -> NewSessionModel {
        NewSessionModel(host: SessionsClient(), hostId: { HostConnections.shared.inUseId }, health: AppHealth.draft, offers: .shared, ensureHost: {
            await withCheckedContinuation { continuation in SessionsHostStarter.shared.ensureRunning { continuation.resume(returning: $0) } }
        }, projects: .shared)
    }

    /// Return with text in the palette: starts a session in the project with the plan the draft would send; the conversation of the app shows the message.
    @MainActor func startSession(in folder: String, text: String) async -> PaletteStart {
        let result = await PanelModel.makeNewSession().startSession(in: folder, text: text)
        if case .started(let id) = result {
            newSession.keep(firstMessage: text.trimmingCharacters(in: .whitespacesAndNewlines), of: id)
            NewSessionPrompts.standard.remember(text)
        }
        return result
    }
}
