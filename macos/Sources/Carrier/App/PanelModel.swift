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
        let actions = SessionActions(host: SocketSessionsHost())
        actions.confirmSessionRemoval = { kind, sessionIds in
            guard let store = CarrierTerminalStore.sharedIfInitialized,
                  let question = await store.pendingConfirmation(
                      for: .owners(sessionIds.map { .session($0) }),
                      removalKind: kind
                  )
            else {
                return true
            }
            return ask(question)
        }
        actions.didRemoveSession = { sessionId in
            CarrierTerminalStore.sharedIfInitialized?.forceCloseAll(for: .session(sessionId))
        }
        actions.forgetDeletedSessions(in: .userDefaults)
        return actions
    }()
    init() {
        // after the terminals of the session are closed, the window leaves it if it is the one on screen
        let closeTerminals = actions.didRemoveSession
        actions.didRemoveSession = { [shell] sessionId in
            closeTerminals(sessionId)
            shell.sessionRemoved(sessionId)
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
    /// The sessions service's sessions (`SessionsPoller`), with which of them are unread.
    var sessions = Sessions()
    /// When the person last saw each session (`SessionSeen`), and the list as the host gave it, before `unread`; nil until the host
    /// answered a list once.
    @ObservationIgnored private var seen = SessionSeen.stored()
    @ObservationIgnored private var hostRows: [SessionRow]?
    /// Holds the place of the sessions that work, so the lists do not move them with each event of their agents (`WorkingOrder`).
    @ObservationIgnored private var workOrder = WorkingOrder()

    /// A new list from the host, on the main thread.
    func adopt(_ rows: [SessionRow]) {
        hostRows = rows
        Task { await actions.learnHost() }
        refreshUnread()
    }

    /// The groups are titled with the projects' names, so a change of the projects sets the rows again. Called once the app is up.
    @MainActor func followProjects() {
        withObservationTracking { _ = ProjectsModel.shared.rows } onChange: { [weak self] in
            DispatchQueue.main.async { self?.refreshUnread(); MainActor.assumeIsolated { self?.followProjects() } }
        }
    }

    /// Prunes persisted/live session terminals only after two consecutive healthy sessions-host polls omit them.
    @MainActor
    func reconcileKnownSessions(_ knownIds: Set<String>) {
        CarrierTerminalStore.lastKnownSessionIds = knownIds
        CarrierTerminalStore.sharedIfInitialized?.reconcileKnownSessions(knownIds)
    }

    /// Sets `unread` again: when the list changes and when the open session does. The session on screen is seen as it moves.
    func refreshUnread() {
        // before the host answered a list there is nothing to compare with: what was seen is neither pruned nor stored
        guard let listed = hostRows else { return }
        var rows = MainActor.assumeIsolated { retitled(listed, projects: ProjectsModel.shared.rows) }
        var viewing: String?
        if case .session(let id) = shell.selection { viewing = id }
        if seen.apply(to: &rows, viewing: viewing) { seen.store() }
        workOrder.apply(to: &rows)
        // a session the person just archived is drawn archived before the host's list says so
        actions.settle(listed)
        let leaving = actions.archiving
        var selected: String?
        if case .session(let id) = shell.selection { selected = id }
        let hostArchived = Set(rows.filter(\.archived).map(\.id))
        MainActor.assumeIsolated { flights.cancelRefused(leaving: leaving, hostArchived: hostArchived) }
        // the snoozes that still hold: one ends at its time, when its session is archived and when it begins to work or wait
        let active = MainActor.assumeIsolated { () -> [String: Date] in
            let active = activeSnoozes(snoozes.entries, rows: rows, now: Date())
            snoozes.settle(active)
            flights.cancelSnoozes(keeping: Set(active.keys))
            return active
        }
        for index in rows.indices {
            let id = rows[index].id
            rows[index].snoozedUntil = active[id]
            if leaving.contains(id) {
                // the row that was in the list, before it is drawn archived: its copy shrinks where it stood
                if rows[index].archived == false, let was = sessions.rows.first(where: { $0.id == id }), was.archived == false {
                    MainActor.assumeIsolated { flights.fly(was, to: .archive, selected: selected == id) }
                }
                rows[index].archived = true
            } else if rows[index].snoozedUntil != nil, rows[index].archived == false, let was = sessions.rows.first(where: { $0.id == id }), was.listed {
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
    func setUnread(_ id: String, _ unread: Bool) {
        if unread { seen.markUnread([id]) } else { seen.markSeen(id, in: hostRows ?? []) }
        seen.store()
        refreshUnread()
    }

    /// New session on a branch, from a session's menu: the draft opens in the project, with a worktree cut from the branch when one is given.
    @MainActor func startNewSession(in base: String, branch: String?) {
        newSession.start(in: base, branch: branch)
        shell.selection = .newSession
    }

    /// The person leaves a session: what it did up to now is seen.
    func leave(_ id: String) {
        seen.markSeen(id, in: hostRows ?? [])
        refreshUnread()
    }
    /// The draft of a new session; it starts the sessions service when it is not running (#503) before it opens the session.
    // built on the main thread, where the app creates its window
    let newSession = MainActor.assumeIsolated { PanelModel.makeNewSession() }

    /// A draft built the way the app's one is. The palette sends through one of its own: sending blanks a draft, which would wipe a message being written.
    @MainActor static func makeNewSession() -> NewSessionModel {
        NewSessionModel(host: SocketSessionsHost(), health: AppHealth.store, offers: .shared, ensureHost: {
            await withCheckedContinuation { continuation in SessionsHostStarter.shared.ensureRunning { continuation.resume(returning: $0) } }
        }, send: EngineConfigSender.app.send, projects: .shared)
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
