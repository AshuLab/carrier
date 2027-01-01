import Foundation

// The Fleet of every host the person added, joined in one list (docs/adr/app/0128): plain values out of what each host last said, so a screen only draws them.

/// What the app knows of one host's Fleet.
public struct FleetHost: Equatable, Sendable {
    /// `ServerChoice.id`.
    public var id: String
    public var name: String
    public var icon: HostIcon
    public var standing: ServerStanding
    /// What its engine said; nil until it is known.
    public var state: ConnectionState?
    /// The last snapshot heard, also from before the app opened.
    public var kept: PanelSnapshot?
    /// Whether the host has an `engine.json`; nil while nobody asked it.
    public var setUp: Bool?
    /// How far its clock is ahead of this device's, in milliseconds.
    public var ahead: Int

    public init(id: String, name: String, icon: HostIcon = .carrier, standing: ServerStanding = .connected(version: nil), state: ConnectionState?, kept: PanelSnapshot? = nil, setUp: Bool? = nil, ahead: Int = 0) {
        (self.id, self.name, self.icon, self.standing, self.state, self.kept, self.setUp, self.ahead) = (id, name, icon, standing, state, kept, setUp, ahead)
    }

    /// `running` answers now; `off` has Fleet stopped, `away` does not answer, and both show what is kept; `connecting` shows nothing yet.
    public enum Mode: Equatable, Sendable { case running, off, away, connecting }

    public var mode: Mode {
        switch state {
        case .running: .running
        case .stopped: .off
        case .unreachable, .incompatible: .away
        case nil: standing.needsAttention ? .away : .connecting
        }
    }

    /// The snapshot to draw: the live one, or the kept one of a host that is off or away.
    public var snapshot: PanelSnapshot? {
        switch mode {
        case .running: if case .running(let live)? = state { live } else { nil }
        case .off, .away: kept
        case .connecting: nil
        }
    }

    /// It takes epics from the queue now.
    public var takesNew: Bool { if mode == .running, let snapshot { snapshot.paused == false && snapshot.isStopping == false } else { false } }
    /// Its Carrier answers and this app cannot read it.
    var isIncompatible: Bool { if case .incompatible? = state { true } else { false } }

    /// Fleet is used there: it runs, it ran, or it is set up and stopped.
    public var hasFleet: Bool { snapshot != nil || kept != nil || (mode == .off && setUp == true) }
    var label: HostLabel { HostLabel(id: id, name: name, icon: icon, status: mode == .away ? .notAnswering : .connected) }
}

public enum FleetSection: CaseIterable, Sendable {
    case yourTurn, ready, halfway, running, queued, finished

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .yourTurn: Copy.epicsYourTurn(bundle: bundle, locale: locale)
        case .ready: Copy.phoneFleetReadyToTest(bundle: bundle, locale: locale)
        case .halfway: Copy.fleetOffHalfway(bundle: bundle, locale: locale)
        case .running: Copy.sidebarRunning(bundle: bundle, locale: locale)
        case .queued: Copy.chatQueued(bundle: bundle, locale: locale)
        case .finished: Copy.sidebarGroupFinished(bundle: bundle, locale: locale)
        }
    }
}

public struct FleetRow: Equatable, Identifiable, Sendable {
    /// An issue is one row, whatever host has it.
    public var id: String { "\(epic.repo)#\(epic.issue)" }
    public var epic: EpicRef
    public var title: String
    /// "carrier #388".
    public var place: String
    /// The host that took it; nil in the queue, and with a single host.
    public var host: HostLabel?
    public var state: EpicMenuState
    public var attention: Attention?
    public var line: String
    /// The word of its button, in Your turn; nil when nothing can be done from here now.
    public var action: String?
    /// Its host does not answer: what is shown is old.
    public var dimmed = false
}

public struct HostFleetNotice: Equatable, Identifiable, Sendable {
    public enum Kind: Equatable, Sendable { case stopped, paused, stopping, problem, repos, old, unreadable }

    public var id: String { "\(host)-\(kind)" }
    public var host: String
    public var kind: Kind
    public var title: String
    public var line: String
}

public struct FleetList: Equatable, Sendable {
    /// What the page is about; `idle` may still have epics that are ready or finished under it.
    public enum Page: Equatable, Sendable { case list, idle, reading, away, none, filteredOut }

    public struct Group: Equatable, Identifiable, Sendable {
        public var id: FleetSection { section }
        public var section: FleetSection
        public var rows: [FleetRow]
    }

    public var page: Page
    /// In order, with the empty ones left out.
    public var groups: [Group]
    public var notices: [HostFleetNotice]
    /// The epics that wait for the person and can be answered now, whatever the filter keeps.
    public var waiting: Int
    /// The hosts still to answer, while others show.
    public var connecting: [String]
    /// The hosts to filter by: the ones with Fleet, when there are two or more.
    public var filterable: [HostLabel]

    /// `only` keeps the epics of that host, and the queue, which nobody has taken.
    public init(_ hosts: [FleetHost], only: String? = nil, now: Date = Date(), bundle: Bundle? = nil, locale: Locale = .current) {
        let words = FleetWords(now: now.epochMilliseconds, several: hosts.count > 1, taking: hosts.count(where: \.takesNew), bundle: bundle, locale: locale)
        let entries = FleetEntry.joined(hosts)
        waiting = entries.count { $0.section == .yourTurn && $0.canBeAnswered }
        let kept = entries.filter { only == nil || $0.section == .queued || $0.host.id == only }
        groups = FleetSection.allCases.compactMap { section in
            let rows = kept.filter { $0.section == section }
            return rows.isEmpty ? nil : Group(section: section, rows: FleetEntry.ordered(rows, in: section).map(words.row))
        }
        notices = hosts.flatMap { words.notices($0, among: hosts.count { $0.mode == .running }) }
        connecting = hosts.filter { $0.mode == .connecting }.map(\.name)
        let fleets = hosts.filter(\.hasFleet)
        filterable = fleets.count > 1 ? fleets.map(\.label) : []
        let atWork = entries.contains { [.yourTurn, .halfway, .running, .queued].contains($0.section) }
        let undecided = hosts.contains { $0.mode == .connecting || ($0.mode == .off && $0.kept == nil && $0.setUp == nil) }
        page =
            if only != nil, groups.isEmpty, entries.isEmpty == false { .filteredOut }
            else if atWork { .list }
            else if undecided { entries.isEmpty ? .reading : .list }
            // its notice says it
            else if fleets.isEmpty, hosts.contains(where: \.isIncompatible) { .list }
            else if fleets.isEmpty { hosts.isEmpty == false && hosts.allSatisfy { $0.mode == .away } ? .away : .none }
            else if hosts.contains(where: \.takesNew) { .idle }
            else { entries.isEmpty && fleets.allSatisfy { $0.mode == .away } ? .away : .list }
    }

    public func rows(_ section: FleetSection) -> [FleetRow] { groups.first { $0.section == section }?.rows ?? [] }
}

/// An epic of one host, before the words.
struct FleetEntry {
    let host: FleetHost
    let subject: EpicSubject
    let section: FleetSection
    /// When it came to be as it is (ms since epoch): what tells the newest of two, and the order of a section.
    let at: Int
    var key: String { Self.key(EpicRef(repo: subject.repo, issue: subject.issue)) }
    static func key(_ epic: EpicRef) -> String { "\(epic.repo)#\(epic.issue)".lowercased() }

    private var isCancelled: Bool { if case .ended(let epic) = subject { epic.status == .cancelled } else { false } }

    /// How close its host is to taking it from the queue: it would now, it answers but is paused or stopping, or it does not run.
    private var nearness: Int { host.takesNew ? 2 : host.mode == .running ? 1 : 0 }

    /// Whether this one is shown when `other` is the same issue.
    private func wins(over other: FleetEntry) -> Bool {
        switch (section == .queued, other.section == .queued) {
        // the one that would take it: what a host out of reach last said of its queue is old
        case (true, true): return nearness == other.nearness ? at < other.at : nearness > other.nearness
        // an issue labelled again after it ended waits again
        case (true, false): return other.section == .finished && at > other.at
        case (false, true): return section != .finished || at >= other.at
        case (false, false): return isCancelled == other.isCancelled ? at > other.at : other.isCancelled
        }
    }

    /// A host that is stopping takes an answer, which waits for the next start, and resumes nothing.
    var canBeAnswered: Bool {
        guard host.mode == .running, let snapshot = host.snapshot, case .active(let epic) = subject else { return false }
        return snapshot.isStopping == false || rowAction(epic, quota: QuotaCan(snapshot.capabilities ?? []), stopping: true, now: snapshot.now, bundle: nil, locale: .current) != nil
    }

    static func joined(_ hosts: [FleetHost]) -> [FleetEntry] {
        var order: [String] = []
        var best: [String: FleetEntry] = [:]
        for entry in hosts.flatMap(entries) {
            guard let known = best[entry.key] else {
                order.append(entry.key)
                best[entry.key] = entry
                continue
            }
            if entry.wins(over: known) { best[entry.key] = entry }
        }
        return order.compactMap { best[$0] }
    }

    static func entries(_ host: FleetHost) -> [FleetEntry] {
        guard let snapshot = host.snapshot else { return [] }
        let active = snapshot.epics.map { epic in
            let stopped = epic.finishedAt ?? epic.lastActivityAt ?? epic.stageSince
            return FleetEntry(
                host: host, subject: .active(epic), section: host.mode == .off ? .halfway : epic.needsYou ? .yourTurn : .running,
                at: epic.needsYou ? stopped : epic.startedAt ?? epic.stageSince)
        }
        let ready = snapshot.done.map { FleetEntry(host: host, subject: .finished($0), section: .ready, at: $0.finishedAt ?? 0) }
        // another host has the one cancelled as taken, and shows it
        let ended = snapshot.finished.filter { $0.cancelKind != "taken" }.map { FleetEntry(host: host, subject: .ended($0), section: .finished, at: $0.finishedAt) }
        let queued = snapshot.queue.enumerated().map { FleetEntry(host: host, subject: .queued($1, position: $0 + 1), section: .queued, at: $1.queuedAt ?? .max) }
        return active + ready + ended + queued
    }

    static func ordered(_ entries: [FleetEntry], in section: FleetSection) -> [FleetEntry] {
        switch section {
        case .yourTurn, .ready, .finished: entries.sorted { $0.at > $1.at }
        case .queued: entries.sorted { $0.at < $1.at }
        case .halfway, .running: entries
        }
    }
}

private struct FleetWords {
    var now: Int
    /// The person has two or more hosts, so a row says which one took it.
    let several: Bool
    /// How many hosts take epics from the queue now.
    let taking: Int
    let bundle: Bundle?
    let locale: Locale

    private func ago(_ at: Int?) -> String { at.map { agoWords(since: $0, now: now, bundle: bundle, locale: locale) } ?? Copy.epicsAgoUnknown(bundle: bundle, locale: locale) }
    private func joined(_ parts: [String?]) -> String { parts.compactMap { $0 }.joined(separator: " · ") }

    /// The times of a host are told by its own clock.
    func row(_ entry: FleetEntry) -> FleetRow {
        var words = self
        words.now += entry.host.ahead
        return words.drawn(entry)
    }

    private func drawn(_ entry: FleetEntry) -> FleetRow {
        let (subject, host) = (entry.subject, entry.host)
        let header = epicHeader(subject, off: host.mode == .off, now: now, bundle: bundle, locale: locale)
        var row = FleetRow(
            epic: EpicRef(host: host.id, repo: subject.repo, issue: subject.issue), title: header.title, place: "\(shortName(subject.repo)) #\(subject.issue)", host: several ? host.label : nil, state: header.state,
            attention: header.attention, line: "", dimmed: host.mode == .away)
        let from = Copy.phoneFleetStatusFrom(ago: ago(host.kept?.now), bundle: bundle, locale: locale)
        switch subject {
        case .queued:
            row.host = nil
            row.line = (host.takesNew == false
                ? Copy.phoneFleetQueueOff(bundle: bundle, locale: locale)
                : taking > 1 ? Copy.phoneFleetQueueFirst(bundle: bundle, locale: locale) : Copy.phoneFleetQueueOne(bundle: bundle, locale: locale))
        case .finished(let done): row.line = joined([done.prNumber.map { Copy.sidebarPr(number: String($0), bundle: bundle, locale: locale) }, host.mode == .away ? from : ago(done.finishedAt)])
        case .ended(let epic): row.line = joined([header.state.label(bundle: bundle, locale: locale), ago(epic.finishedAt)])
        case .active(let epic):
            switch host.mode {
            case .running:
                row.line = epic.needsYou
                    ? joined([sentenceCased(interventionLine(epic, bundle: bundle, locale: locale)), ago(entry.at)])
                    : goesOnLine(epic, now: now, bundle: bundle, locale: locale) ?? sentenceCased(runningLine(epic, bundle: bundle, locale: locale))
                if epic.needsYou { row.action = action(epic, host.snapshot) }
            case .off:
                row.line = joined([
                    epic.needsYou ? Copy.fleetOffYourTurn(bundle: bundle, locale: locale) : Copy.fleetOffStoppedAt(stage: runningLine(epic, bundle: bundle, locale: locale), bundle: bundle, locale: locale),
                    ago(host.kept?.now),
                ])
            case .away, .connecting: row.line = from
            }
        }
        return row
    }

    /// What to do on its page, or View for a stop that is read before it is acted on.
    private func action(_ epic: PanelEpic, _ snapshot: PanelSnapshot?) -> String {
        let can = snapshot?.capabilities ?? []
        let asked = can.contains(.resumeWithAnswer)
            ? rowAction(epic, quota: QuotaCan(can), stopping: snapshot?.isStopping == true, now: now, bundle: bundle, locale: locale) : nil
        return asked ?? Copy.serversViewButton(bundle: bundle, locale: locale)
    }

    func notices(_ host: FleetHost, among running: Int) -> [HostFleetNotice] {
        func notice(_ kind: HostFleetNotice.Kind, _ title: String, _ line: String) -> HostFleetNotice { HostFleetNotice(host: host.id, kind: kind, title: title, line: line) }
        let name = host.name
        switch host.state {
        case .incompatible?:
            return [
                notice(.unreadable, Copy.phoneFleetUnreadableTitle(name: name, bundle: bundle, locale: locale), Copy.phoneFleetUnreadableLine(bundle: bundle, locale: locale))
            ]
        case .stopped? where host.hasFleet:
            return [notice(.stopped, Copy.phoneFleetStoppedTitle(name: name, bundle: bundle, locale: locale), Copy.phoneFleetStoppedLine(bundle: bundle, locale: locale))]
        case .running(let snapshot)?:
            var said: [HostFleetNotice] = []
            if let problem = snapshot.problem { said.append(notice(.problem, Copy.phoneFleetProblemTitle(name: name, bundle: bundle, locale: locale), problem)) }
            let refused = (snapshot.watched ?? []).filter { $0.ok == false }
            if let first = refused.first, snapshot.problem == nil {
                let names = refused.map { shortName($0.repo) }
                let why = first.error ?? Copy.phoneFleetRepoLine(bundle: bundle, locale: locale)
                said.append(refused.count == 1
                    ? notice(.repos, Copy.phoneFleetRepoTitle(name: name, repo: names[0], bundle: bundle, locale: locale), why)
                    : notice(.repos, Copy.phoneFleetReposTitle(name: name, count: refused.count, bundle: bundle, locale: locale), "\(names.joined(separator: ", ")): \(why)"))
            }
            if snapshot.isStopping {
                said.append(notice(.stopping, Copy.phoneFleetStoppingTitle(name: name, bundle: bundle, locale: locale), Copy.phoneFleetStoppingLine(bundle: bundle, locale: locale)))
            } else if snapshot.paused {
                said.append(notice(.paused, Copy.phoneFleetPausedTitle(name: name, bundle: bundle, locale: locale), Copy.phoneFleetPausedLine(bundle: bundle, locale: locale)))
            }
            if running > 1, snapshot.capabilities?.contains(.claims) == false {
                said.append(notice(.old, Copy.phoneFleetOldTitle(name: name, bundle: bundle, locale: locale), Copy.phoneFleetOldLine(bundle: bundle, locale: locale)))
            }
            return said
        case .stopped?, .unreachable?, nil: return []
        }
    }
}
