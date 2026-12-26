import Foundation
import Observation

// The iPhone's Sessions list as one observable value: the rows of every server with the marks they carry (ADR 0103), the Mac sidebar's rules over them (`sidebarSessions`, `SessionFilter`) and what the
// person does to a row (pin, snooze, mark as unread, archive, rename, delete), shown at once and sent to the session's server. The Mac's window does the same inside its own model (`PanelModel`), with
// the terminals and the flights of its rows in it; this one is what a list with no window needs, and the views only draw it.

/// A question the person answers before something is done: an alert with `confirm` as its button, which is red when what it does cannot be undone.
public struct SessionQuestion: Identifiable {
    public let id = UUID()
    public let question: Question
    public let destructive: Bool
    public let confirm: () -> Void
}

@MainActor @Observable public final class SessionsList {
    /// The sessions as the sidebar's rules list them, for the filter, the search and the sort in force.
    public private(set) var sidebar = SidebarSessions()
    /// The list the phone draws: the Mac's groups (`sessionGroups`) in `sort`, Pinned first, the filter applied.
    public private(set) var groups: [SessionGroup] = []
    /// What a search finds: every session that matches, archived and snoozed ones too, in one group; empty while nothing is searched.
    public private(set) var found = SessionsPage(subtitle: "", groups: [], emptyState: nil)
    /// Every session of the servers that are not hidden and answered, with the marks it carries and what the person just did to them.
    public private(set) var rows: [SessionRow] = []
    /// The same, with the sessions of the hidden servers: what a host's own page, and a session opened from it, read.
    public private(set) var allRows: [SessionRow] = []
    /// The servers, in the order the person added them, each with how it stands.
    public private(set) var hosts: [HostLabel] = []
    /// The line under the title: how many are active, how many wait for the person.
    public private(set) var subtitle = ""
    /// How many sessions wait for the person, are snoozed and are archived, for the foot of the list.
    public private(set) var waiting = 0
    /// How many sessions wait for the person: the number on the Sessions tab.
    public var needsYouCount: Int { waiting }
    public private(set) var snoozedCount = 0
    public private(set) var archivedCount = 0
    /// No server has answered a list yet: what is empty is not read, so the list says it is reading and not that there is nothing.
    public private(set) var reading = true
    /// The servers whose list was read: a session of one of them that its list does not have any more is gone. Rows still kept on disk (`keptHosts`) say nothing of that.
    private var readHosts: Set<String> = []
    @ObservationIgnored private var keptHosts: Set<String> = []
    /// What the list is about: reading, nothing shown (every server hidden, none answers, no sessions), or the sessions.
    public private(set) var place = SessionsPlace.reading
    /// The servers the person hid from the list (`ServerRecord.hidden`, the Remote Hosts view's "Show in Sessions" switch), by server id; their sessions are left out.
    public var hidden: Set<String> { Set(hosts.filter(\.hidden).map(\.id)) }
    /// What the person has folded: kept on the device, by server id.
    public internal(set) var folded: Set<String>

    /// What the filter keeps, shared by the list and the search while the app runs and not kept between launches.
    public var filter = SessionFilter() { didSet { if filter != oldValue { refresh() } } }
    /// What the bar's search holds.
    public var query = "" { didSet { if query != oldValue { refresh() } } }
    /// The last searches, newest first (`RecentSearches`).
    public internal(set) var recent: [String] = []
    /// What went wrong, in words, to tell in an alert: a server refusing a mark or an action.
    public var refusal: String?
    /// Counts what the person asked for that could not be done because its server does not answer: the screen says it in a toast, never in an alert.
    public private(set) var missed = 0
    /// A question to answer before archiving a session that has processes or deleting one; the view draws it as an alert.
    public var asking: SessionQuestion?
    /// The draft just discarded, while it can still be undone (ADR 0110).
    public let draftUndo = DraftUndo()

    @ObservationIgnored public let actions: SessionActions
    @ObservationIgnored private let titles: TitleRegeneration
    @ObservationIgnored let store: SidebarStore
    @ObservationIgnored let setHidden: @MainActor (String, Bool) -> Void
    @ObservationIgnored private let clock: @MainActor () -> Date
    @ObservationIgnored let recents: RecentSearches
    /// Each server's list as it gave it, with the marks its sessions carry; a server is here once it answered a list.
    @ObservationIgnored private var hostRows: [String: [SessionRow]] = [:]
    @ObservationIgnored private var workOrder = WorkingOrder()
    @ObservationIgnored private let seen: SeenMarks
    /// The session open on screen (`open`): read as it moves, so it is seen once its turn ended and never reads unread meanwhile.
    @ObservationIgnored private var viewing: SessionKey?
    /// The lock covers the app: the session that stays open under it is not being read, so nothing of it is marked as seen until it opens.
    @ObservationIgnored public var covered = false {
        didSet { if oldValue, covered == false { refresh() } }
    }
    @ObservationIgnored private var wake: Task<Void, Never>?
    @ObservationIgnored private var feed: Task<Void, Never>?

    public init(
        actions: SessionActions, store: SidebarStore = SidebarStore(), clock: @escaping @MainActor () -> Date = { Date() }, hiding: @escaping @MainActor (String, Bool) -> Void = { _, _ in },
        titles: TitleRegeneration = .shared, recents: RecentSearches = RecentSearches()
    ) {
        self.actions = actions
        self.titles = titles
        seen = SeenMarks(actions: actions)
        self.store = store
        self.clock = clock
        self.recents = recents
        recent = recents.items
        setHidden = hiding
        folded = store.foldedHosts
        actions.archivingChanged = { [weak self] in Task { @MainActor in self?.refresh() } }
    }

    /// The list over the app's connections: a request that went through reads the lists again, as the Mac's window does.
    public convenience init(connections: HostConnections, store: SidebarStore = SidebarStore(), recents: RecentSearches = RecentSearches()) {
        let actions = SessionActions(hosts: { connections.client(for: $0) })
        actions.changed = { key in Task { @MainActor in connections.client(for: key)?.refreshSessions(archived: true) } }
        self.init(actions: actions, store: store, hiding: { connections.setHidden($1, forHost: $0) }, recents: recents)
    }

    // MARK: - What brings the sessions

    /// Follows every server's sessions from now on: a change notice makes the server's list be read, and what it read comes here (`AllSessions`); nothing is asked on a timer. A second call does nothing.
    /// The list is held by the screen that shows it, so this ends with it, at the next change.
    public func start(following all: AllSessions) {
        guard feed == nil else { return }
        setHosts(all.labels)
        followLabels(of: all)
        feed = Task { [weak self] in
            for await change in all.updates() {
                guard let self else { return }
                adopt(change)
            }
        }
    }

    private func followLabels(of all: AllSessions) {
        withObservationTracking { _ = all.labels } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.setHosts(all.labels)
                self.followLabels(of: all)
            }
        }
    }

    /// A change of one server's sessions (`AllSessions.updates`). A server that is gone, or has no list, takes its rows with it.
    public func adopt(_ change: HostSessions) {
        (hostRows[change.host], keptHosts) = (change.read ? change.rows.filter { $0.call == false } : nil, change.kept ? keptHosts.union([change.host]) : keptHosts.subtracting([change.host]))
        refresh()
    }

    /// The servers as `AllSessions.labels` says them: a rename, a new icon, one that stops answering or comes back, one added or removed.
    public func setHosts(_ labels: [HostLabel]) {
        guard labels != hosts else { return }
        hosts = labels
        // a server that left takes what the person kept of it with it
        let present = Set(labels.map(\.id))
        if folded.isSubset(of: present) == false { folded.formIntersection(present); store.foldedHosts = folded }
        // a host ticked in the filter that is gone, or the only one left, means nothing now
        let kept = filter.keeping(hosts: labels)
        if filter != kept { filter = kept } else { refresh() }
    }

    // MARK: - What the person does to a session

    /// Pin or unpin.
    public func pin(_ key: SessionKey, _ pinned: Bool) {
        guard reaches(key.host) else { return }
        guard let row = held(key) else { return }
        mark(.pinned(pinned), of: row) { await $0.pin(key, pinned) }
    }

    /// Snooze until a time, or bring the session back with nil. A time that is not in the future cannot hold (`activeSnoozes` would drop it at once), so it is refused.
    public func snooze(_ key: SessionKey, until date: Date?) {
        guard reaches(key.host) else { return }
        guard let row = held(key) else { return }
        if let date {
            if date <= clock() { return }
            if let why = snoozeBlock(row) { return refusal = why }
        }
        mark(.snoozed(date), of: row) { await $0.snooze(key, until: date) }
    }

    /// Mark as unread or as read: unread is the epoch, which the server keeps for every client.
    public func setUnread(_ key: SessionKey, _ unread: Bool) {
        guard reaches(key.host) else { return }
        guard let row = held(key) else { return }
        let at = unread ? Date(timeIntervalSince1970: 0) : row.updatedAt
        seen.marked(key, at: at)
        mark(.seen(at), of: row) { await $0.seen(key, at: at) }
    }

    /// Archive; one with background processes asks first what the archive stops. What the host refuses (a session that works) is told.
    public func archive(_ row: SessionRow) {
        guard reaches(row.key.host) else { return }
        if let why = archiveBlock(row) { return refusal = why }
        guard let question = archiveStopsQuestion(row) else { return archiveNow(row) }
        asking = SessionQuestion(question: question, destructive: false) { [weak self] in self?.archiveNow(row) }
    }

    private func archiveNow(_ row: SessionRow) {
        Task { if let refusal = await actions.archive(row.key) { tell(refusal) } }
    }

    /// Ends the turn that is in progress.
    public func stop(_ key: SessionKey) {
        guard reaches(key.host) else { return }
        Task { if let refusal = await actions.stop(key) { tell(refusal) } }
    }

    /// Closes the session's agent: the row reads asleep at once, and a refusal puts it back awake with the words. A message wakes it.
    public func sleep(_ key: SessionKey) {
        guard reaches(key.host) else { return }
        guard held(key) != nil else { return }
        setAsleep(true, on: key)
        Task { [actions] in
            guard let refusal = await actions.sleep(key) else { return }
            setAsleep(false, on: key)
            tell(refusal)
        }
    }

    private func setAsleep(_ asleep: Bool, on key: SessionKey) {
        guard let at = hostRows[key.host]?.firstIndex(where: { $0.key == key }) else { return }
        hostRows[key.host]?[at].asleep = asleep
        refresh()
    }

    /// Has the host write the title again; `TitleRegeneration` keeps the old one shown while it is written, for the bar to say it works. What the host refuses is told.
    public func regenerateTitle(_ key: SessionKey) {
        guard reaches(key.host) else { return }
        guard let row = held(key) else { return }
        Task { [actions, titles] in
            if let refusal = await titles.regenerate(key, showing: row.title, write: { await actions.regeneratedTitle(key) }) { self.tell(refusal) }
        }
    }

    public func restore(_ row: SessionRow) {
        guard reaches(row.key.host) else { return }
        Task { if let refusal = await actions.restore(row.key) { tell(refusal) } }
    }

    /// False when its server does not answer: nothing was sent.
    @discardableResult public func rename(_ key: SessionKey, to title: String) -> Bool {
        guard reaches(key.host) else { return false }
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard title.isEmpty == false else { return true }
        Task { if let refusal = await actions.rename(key, title) { tell(refusal) } }
        return true
    }

    /// Delete after asking what it discards, unless the person switched the question off and it stops nothing.
    public func delete(_ row: SessionRow) {
        guard reaches(row.key.host) else { return }
        if let why = deleteBlock(row) { return refusal = why }
        Task { [weak self, actions] in
            switch await actions.confirmDelete(row) {
            case .refused(let refusal): self?.tell(refusal)
            case .ask(let question): self?.asking = SessionQuestion(question: question, destructive: true) { [weak self] in self?.deleteNow(row) }
            case .proceed: self?.deleteNow(row)
            }
        }
    }

    private func deleteNow(_ row: SessionRow) {
        Task { if let refusal = await actions.delete(row.key) { tell(refusal) } }
    }

    /// False when its server does not answer: the draft stays.
    @discardableResult public func discardNewDraft(_ row: NewSessionDraftRow) -> Bool {
        guard reaches(row.host) else { return false }
        draftUndo.discardNewDraft(row, actions: actions)
        return true
    }

    public func discardSessionDraft(_ row: SessionRow) {
        guard reaches(row.key.host) else { return }
        draftUndo.discardSessionDraft(row, actions: actions)
    }

    public func undoDeletedDraft() { draftUndo.undo(actions: actions) }

    /// The row of a session, of a hidden server too.
    public func row(for key: SessionKey) -> SessionRow? { allRows.first { $0.key == key } }

    private func tell(_ words: String) {
        if Refusal.saysConnection(words) { missed += 1 } else { refusal = words }
    }

    /// Whether the server `host` can be asked now; if not, the toast says so and nothing is tried.
    private func reaches(_ host: String) -> Bool {
        guard hosts.first(where: { $0.id == host })?.notAnswering == true else { return true }
        missed += 1
        return false
    }

    private func held(_ key: SessionKey) -> SessionRow? { hostRows[key.host]?.first { $0.key == key } }

    /// A mark shows on the row at once and goes to the session's server; the server's change notice then brings the same. What the server refuses (a server older than the app does not know the
    /// request) is told in words and the row goes back as it was.
    private func mark(_ mark: SessionMark, of row: SessionRow, _ send: @escaping (SessionActions) async -> String?) {
        show(mark, on: row.key)
        let before: SessionMark = switch mark {
        case .pinned: .pinned(row.pinned)
        case .snoozed: .snoozed(row.snoozedUntil)
        case .seen: .seen(row.seenAt)
        }
        Task { [actions] in
            guard let refusal = await send(actions) else { return }
            show(before, on: row.key)
            tell(refusal)
        }
    }

    /// Changes the row as held, as the server will: nothing else is asked.
    private func show(_ mark: SessionMark, on key: SessionKey, redraw: Bool = true) {
        guard let at = hostRows[key.host]?.firstIndex(where: { $0.key == key }) else { return }
        hostRows[key.host]?[at].apply(mark)
        if redraw { refresh() }
    }

    /// A snooze that stopped before its time is brought back on the server too. Not told when it fails: the row is shown back already, and the next list says what the server holds.
    private func endSnooze(_ key: SessionKey) {
        show(.snoozed(nil), on: key, redraw: false)
        Task { [actions] in _ = await actions.snooze(key, until: nil) }
    }

    /// Whether another device deleted the session: its server's list was read and does not have it. A server that has not answered, or that is hidden from the list, says nothing of it.
    public func isGone(_ key: SessionKey) -> Bool {
        readHosts.contains(key.host) && hidden.contains(key.host) == false && rows.contains { $0.key == key } == false
    }

    /// The person opens a session: it is seen as it moves from now on, and a row that read unread stops at once.
    public func open(_ key: SessionKey) {
        viewing = key
        refresh()
    }

    /// The person leaves the session: what it did up to now is seen. Only the session that is open leaves, so a screen that closes after another opened does not undo it.
    public func leave(_ key: SessionKey) {
        guard viewing == key else { return }
        viewing = nil
        sendOwedSeen(hostRows.values.flatMap { $0 }, leaving: key)
        refresh()
    }

    /// The `seen` the servers are owed (`seenToSend`): not the person's doing, so a refusal is not told.
    private func sendOwedSeen(_ rows: [SessionRow], leaving: SessionKey? = nil) {
        for (key, at) in seen.send(rows, viewing: covered ? nil : viewing, leaving: leaving) { show(.seen(at), on: key, redraw: false) }
    }

    // MARK: - What the list shows

    /// Sets the lists again: when a server's list changes, when a mark is made and when the person filters, searches or sorts. A snooze that stopped holding (its time passed, its session began to work or was
    /// archived) leaves its row now, and a `seen` a server is owed is asked.
    func refresh() {
        // a server that left takes its rows with it
        let present = Set(hosts.map(\.id))
        if hostRows.keys.contains(where: { present.contains($0) == false }) { hostRows = hostRows.filter { present.contains($0.key) } }
        reading = hostRows.isEmpty && hosts.contains { $0.status == .reading }
        let listed = hosts.flatMap { hostRows[$0.id] ?? [] }
        var rows = listed
        workOrder.apply(to: &rows)
        if let viewing, let at = rows.firstIndex(where: { $0.key == viewing }) { rows[at].unread = false }
        // a session the person just archived is drawn archived before the server's list says so
        actions.settle(listed)
        let leaving = actions.archiving
        let now = clock()
        let holding = activeSnoozes(rows, now: now)
        for index in rows.indices {
            let key = rows[index].key
            // cut short before its time: the server is told, or the session would be put off again when it stops
            if let until = rows[index].snoozedUntil, until > now, holding[key] == nil, rows[index].stale == false { endSnooze(key) }
            rows[index].snoozedUntil = holding[key]
            if leaving.contains(key) { rows[index].archived = true }
        }
        sendOwedSeen(rows)
        if readHosts != Set(hostRows.keys).subtracting(keptHosts) { readHosts = Set(hostRows.keys).subtracting(keptHosts) }
        scheduleWake(holding.values.min())
        let visible = rows.filter { hidden.contains($0.host) == false }
        self.rows = visible
        allRows = rows
        waiting = Sessions(rows: visible, hosts: hosts).waiting
        snoozedCount = CarrierCore.snoozedCount(visible)
        archivedCount = CarrierCore.archivedCount(visible)
        groups = sessionGroups(visible.filter(filter.matches), by: sort, hosts: hosts, now: now)
        sidebar = sidebarSessions(rows, hosts: hosts, by: sort, query: query, filter: filter, folded: folded, hidden: hidden, now: now)
        let searching = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        found = searching ? sessionsPage(visible, by: sort, query: query, filter: filter, hosts: hosts, now: now) : SessionsPage(subtitle: "", groups: [], emptyState: nil)
        let shown = searching ? found.groups.reduce(0) { $0 + $1.rows.count } : sidebar.shown
        place = sessionsPlace(hosts: hosts, reading: reading, shown: sidebar.shown)
        subtitle = (searching ? nil : filter.summary(hosts: hosts))
            ?? sessionsSubtitle(active: visible.filter { $0.archived == false }.count, waiting: waiting, shown: shown, filtered: filter.count > 0, searching: searching)
    }

    /// The lists are read again when the first snooze comes back (and once more a moment after, so a clock a little behind does not miss it).
    private func scheduleWake(_ next: Date?) {
        wake?.cancel()
        guard let next else { return }
        let seconds = max(1, next.timeIntervalSince(clock())) + 0.5
        wake = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard Task.isCancelled == false else { return }
            self?.refresh()
        }
    }
}
