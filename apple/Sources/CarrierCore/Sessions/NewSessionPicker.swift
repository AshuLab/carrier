import Foundation
import Observation

// Where a new session starts on the phone: the project first, from every server that answers (docs/specs/iphone-app.md, story 7). The rules are values, which the screens draw: `pickerSections` (one group for each server, the Projects tab)
// and, over it, `pickerList` and `pickerNotices` (the one list of the New session picker). `NewSessionPicker` reads each server's projects through its connection and makes the draft of the one the person picks, on the server its project is on.

/// What the picker knows of one server: how it stands, the projects it listed and why it could not be read.
public struct PickerHost: Equatable, Sendable {
    public let id: String
    public let name: String
    public let icon: HostIcon
    /// The server answers its sessions service now: only then can a session start on it.
    public let answers: Bool
    public var rows: [ProjectRow]
    /// The server was asked at least once (its projects, or why not).
    public var loaded: Bool
    /// Why a server that answers could not give its projects, in words.
    public var problem: String?
    /// The server's home folder, what `~` in a project's path or a session's folder stands for.
    public var home: String
    /// Why a server that does not answer does not, when the person can fix it (`ServerStanding.forThePerson`), as the Sessions tab says it.
    public var standing: ServerStanding?

    public init(id: String, name: String, icon: HostIcon = .carrier, answers: Bool, rows: [ProjectRow] = [], loaded: Bool = true, problem: String? = nil, home: String = "", standing: ServerStanding? = nil) {
        (self.id, self.name, self.icon, self.answers, self.rows, self.loaded, self.problem, self.home, self.standing) = (id, name, icon, answers, rows, loaded, problem, home, standing)
    }
}

/// A project of a server, as the picker lists it.
public struct PickerProject: Equatable, Identifiable, Sendable {
    public let host: String
    public let hostName: String
    public let hostIcon: HostIcon
    public let row: ProjectRow
    public let home: String
    public var id: String { host + row.path }
}

/// One server's part of the picker: its heading, and its projects or why there are none.
public struct PickerSection: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let icon: HostIcon
    /// "3 projects", "Reading projects…", "Not answering" or what the person can fix ("Needs a token").
    public let status: String
    public let answers: Bool
    /// The server's first read is on its way: skeleton rows.
    public let loading: Bool
    public let projects: [PickerProject]
    /// What stands where the projects would: why a server that answers has none, nil when it has some or is not answering.
    public let note: String?
    /// The server has projects and the search matches none of them.
    public let unmatched: Bool
    /// The server was read and has no project to offer.
    public var hasNone = false
}

/// The picker's sections, in the order of `hosts`. A project the person hid from New session, one whose folder is gone and one that is a clone on its way are not offered; a server that does not answer has no projects listed, only its
/// heading saying so, and cannot be picked. `query` matches a project's name, repository, path or tag. Each server's projects are the ones a session worked in last first, then by name.
public func pickerSections(_ hosts: [PickerHost], query: String = "", bundle: Bundle? = nil, locale: Locale = .current) -> [PickerSection] {
    hosts.map { host in
        let offered = host.rows.filter { $0.hidden == false && $0.status == .ready && $0.clone == nil }
        let listed = host.answers && host.problem == nil ? projectList(offered, query: query, order: ProjectSortKey.lastActive.order) : []
        let loading = host.answers && host.loaded == false
        let status: String
        let note: String?
        var unmatched = false, hasNone = false
        if host.answers == false {
            (status, note) = (host.standing?.words(bundle: bundle, locale: locale) ?? Copy.phoneServerNotAnswering(bundle: bundle, locale: locale), nil)
        } else if loading {
            (status, note) = (Copy.projectsHostReading(bundle: bundle, locale: locale), nil)
        } else if let problem = host.problem {
            (status, note) = (Copy.projectsHostProblemTitle(bundle: bundle, locale: locale), problem)
        } else {
            status = Copy.projectsHostCount(count: listed.count, bundle: bundle, locale: locale)
            unmatched = listed.isEmpty && offered.isEmpty == false
            hasNone = offered.isEmpty
            note = listed.isEmpty ? (unmatched ? Copy.phoneNewSessionNoMatch(bundle: bundle, locale: locale) : Copy.phoneNewSessionNoProjects(bundle: bundle, locale: locale)) : nil
        }
        return PickerSection(
            id: host.id, name: host.name, icon: host.icon, status: status, answers: host.answers, loading: loading,
            projects: listed.map { PickerProject(host: host.id, hostName: host.name, hostIcon: host.icon, row: $0, home: host.home) }, note: note, unmatched: unmatched, hasNone: hasNone)
    }
}

/// The New session picker's one list: the projects of every server that answers, or of `server` alone, the pinned first, then the one a session worked in last, then by name (the order of the Mac's sheet, `projectPrecedes`).
/// Two that order the same (one folder name on two servers) keep the order of the servers.
public func pickerList(_ sections: [PickerSection], server: String? = nil) -> [PickerProject] {
    let order = ProjectSortKey.lastActive.order
    let projects = sections.filter { server == nil || $0.id == server }.flatMap(\.projects)
    return projects.enumerated().sorted { a, b in
        if projectPrecedes(a.element.row, b.element.row, order: order) { return true }
        if projectPrecedes(b.element.row, a.element.row, order: order) { return false }
        return a.offset < b.offset
    }.map(\.element)
}

/// The servers that have something to say under the list, of all or of `server` alone: one that does not answer, one being read, one that could not give its projects and one that has none.
/// A server whose projects the search does not match says nothing.
public func pickerNotices(_ sections: [PickerSection], server: String? = nil) -> [PickerSection] {
    sections.filter { section in
        (server == nil || section.id == server) && (section.answers == false || section.loading || (section.note != nil && section.unmatched == false))
    }
}

/// The projects a session worked in most recently, across the servers that answer, newest first.
public func recentProjects(_ sections: [PickerSection], limit: Int = 3) -> [PickerProject] {
    let worked = sections.filter(\.answers).flatMap(\.projects).filter { $0.row.lastActive != nil }
    return Array(worked.sorted { ($0.row.lastActive ?? .distantPast) > ($1.row.lastActive ?? .distantPast) }.prefix(limit))
}

/// Reads the projects of every server and makes the draft of the one picked. A server is read through its own connection and `ProjectsModel` (the Mac's rules), once when the picker opens and again on the
/// notices it pushes; a server that does not answer is not asked.
@MainActor @Observable public final class NewSessionPicker {
    public var query = ""
    /// The server the person narrowed the list to, nil for all of them.
    public var server: String?
    /// A first message with no project yet (a cancelled preparation gave it back): the next draft starts with it.
    @ObservationIgnored private var kept = ""
    @ObservationIgnored let connections: HostConnections
    /// The one server whose projects are offered, when the person started from its page; nil offers every server's.
    @ObservationIgnored private let only: String?
    /// The picker whose project models this one reads, so what that one has read is here from the start and each server has one model.
    @ObservationIgnored private let shared: NewSessionPicker?
    @ObservationIgnored private var models: [String: ProjectsModel] = [:]
    @ObservationIgnored private let log: (String) -> Void
    @ObservationIgnored let bundle: Bundle?
    @ObservationIgnored let locale: Locale

    public init(connections: HostConnections, log: @escaping (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) }, bundle: Bundle? = nil, locale: Locale = .current, only: String? = nil, sharing shared: NewSessionPicker? = nil) {
        (self.connections, self.log, self.bundle, self.locale, self.only, self.shared) = (connections, log, bundle, locale, only, shared)
    }

    /// The app's one picker, which the sheets' and the screens' share.
    var root: NewSessionPicker { shared?.root ?? self }
    /// The new session screens that were left and whose draft the server has not got yet: held until it does, so resuming that draft carries on with it.
    @ObservationIgnored private var leftChats: [NewChat] = []

    func keep(_ chat: NewChat) {
        if root.leftChats.contains(where: { $0 === chat }) == false { root.leftChats.append(chat) }
    }
    func release(_ chat: NewChat) { root.leftChats.removeAll { $0 === chat } }
    func left(_ row: NewSessionDraftRow) -> NewChat? { root.leftChats.first { $0.draft?.savedDraftId == row.record.id && $0.draft?.hostId == row.host } }
    /// The person discards a saved draft: nothing goes on saving it, not even a save that waits for a file.
    /// `open` is the new session on screen beside the list: when the draft is its own, it is emptied too, or leaving it would save it again.
    public func forget(_ row: NewSessionDraftRow, open: NewChat? = nil) {
        for chat in [left(row), open?.holds(row) == true ? open : nil].compactMap({ $0 }) {
            chat.stopSaving()
            chat.draft?.dropSaves()
            chat.draft?.blank()
        }
    }

    private var shown: [HostConnection] { connections.shown.filter { only == nil || $0.id == only } }

    func model(for connection: HostConnection) -> ProjectsModel {
        if let shared { return shared.model(for: connection) }
        if let known = models[connection.id] { return known }
        let made = ProjectsModel(
            host: connection.client, bundle: bundle, locale: locale, isLocal: { false }, name: { connection.name },
            reachable: { [weak connection] in connection?.reach.answers == true })
        models[connection.id] = made
        return made
    }

    /// The model of the server `host`, the one the picker reads and follows: a project's page asks it for the project's disk and worktrees, so the phone has one model for each server and not two.
    public func projectsModel(for host: String) -> ProjectsModel? { connections.connection(for: host).map { model(for: $0) } }

    /// What each server says now, in the order of the connections: the Observation of the models and the connections is what redraws the screen.
    public var hosts: [PickerHost] {
        shown.map { connection in
            let model = model(for: connection)
            let answers = connection.reach.answers
            let sessions = sessionRows((connection.sessions?.active ?? []) + (connection.sessions?.archived ?? []), host: connection.id, bundle: bundle, locale: locale)
            return PickerHost(
                id: connection.id, name: connection.name, icon: connection.icon, answers: answers,
                rows: projectsWithLastActive(model.rows, sessions: sessions, home: model.home), loaded: model.loaded, problem: model.hostProblem, home: model.home,
                standing: ServerStanding(of: connection).forThePerson)
        }
    }

    public var sections: [PickerSection] { pickerSections(hosts, query: query, bundle: bundle, locale: locale) }

    /// The server the list is narrowed to, as long as it is still one of those offered.
    public var narrowed: String? { server.flatMap { wanted in shown.contains { $0.id == wanted } ? wanted : nil } }

    /// The main server: the first of the person's list, in the order they were added, as a new session's host falls back to it (`newSessionHost`). The phone has no This Mac.
    public var mainHost: String? { connections.shown.first?.id }

    /// The name a project's row gives its server: none for one of the main server.
    public func serverName(of project: PickerProject) -> String? { project.host == mainHost ? nil : project.hostName }

    /// The servers that answer now: a screen reads again (`refresh`) when it changes, so one that connects after the picker opened is read when it does.
    public var answering: [String] { shown.filter { $0.reach.answers }.map(\.id) }

    /// Reads each server that answers, all at once, and follows what each says changed; with the list open, a server that comes back is read when it does.
    public func refresh() async {
        await withTaskGroup(of: Void.self) { group in
            for connection in shown where connection.reach.answers {
                let model = model(for: connection)
                group.addTask { @MainActor in
                    await model.refresh()
                    await model.followNotices()
                }
            }
        }
    }

    /// Keeps `text` for the next project picked while this picker lives; an empty one lets go of what was kept.
    public func keep(_ text: String) { kept = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : text }

    /// The draft of a new session in `project`, on the server it is on: the project chosen as the Mac's `+` of a workspace does, so its agent, where it works and its base branch are what the project says. `load` and `loadOptions` make it ready.
    public func draft(for project: PickerProject) -> NewSessionModel? {
        guard let model = draft(on: project.host) else { return nil }
        model.start(in: project.row.path, host: project.host)
        return model
    }

    /// A draft on `host` with nothing chosen yet, for a caller that chooses the workspace itself.
    public func draft(on host: String) -> NewSessionModel? {
        connections.connection(for: host).map { newDraft(on: $0) }
    }

    /// Moves a draft to another project, on any server: what was written and the files stay (the files go again to another server), and the branch, the worktree and, on another server, the agent start over for it.
    /// Nothing of the old workspace can be sent meanwhile: it is dropped before the new one is read. False, and the draft says why, when a file it holds cannot leave its server.
    @discardableResult public func move(_ draft: NewSessionModel, to project: PickerProject) -> Bool {
        guard draft.canMove(to: project.host) else {
            draft.refuseMove()
            return false
        }
        draft.refusal = nil
        draft.clearWorkspace()
        if draft.hostId != project.host { draft.choose(host: project.host) }
        draft.start(in: project.row.path, host: project.host)
        return true
    }

    /// Moves a draft to a Scratch session on `host`; false for a server that cannot start one, and for a file that cannot leave the draft's server.
    @discardableResult public func moveToScratch(_ draft: NewSessionModel, on host: String) -> Bool {
        guard draft.canStartScratch(on: host) else { return false }
        guard draft.canMove(to: host) else {
            draft.refuseMove()
            return false
        }
        draft.refusal = nil
        draft.clearWorkspace()
        if draft.hostId != host { draft.choose(host: host) }
        return draft.startScratch(on: host)
    }

    /// The server a Scratch session starts on: `wanted` when it answers and has scratch sessions, else the first that does; nil when none does (an older server has none).
    public func scratchHost(preferring wanted: String?) -> String? {
        let able = shown.filter { $0.reach.answers && $0.offers?.scratch == true }.map(\.id)
        return wanted.flatMap { able.contains($0) ? $0 : nil } ?? able.first
    }

    /// The server the picker's Scratch starts on: the one the list is narrowed to, and none when that one cannot; with the list of all, the server of the latest project when it can, else the first that does.
    public var scratchTarget: String? {
        if let narrowed { return scratchHost(preferring: narrowed) == narrowed ? narrowed : nil }
        return scratchHost(preferring: recentProjects(sections).first?.host)
    }

    /// The draft of a Scratch session on `host`: no project, a new empty folder the server makes when the first message is sent (`NewSessionModel.startScratch`). Nil when that server cannot start one.
    public func scratchDraft(on host: String) -> NewSessionModel? {
        guard let connection = connections.connection(for: host), connection.reach.answers, connection.offers?.scratch == true else { return nil }
        let model = newDraft(on: connection)
        guard model.startScratch(on: host) else { return nil }
        return model
    }

    /// The servers as a draft chooses among them: it moves to another one with what it takes there (`NewSessionModel.choose(host:)`), and its saved draft goes with it.
    private var draftHosts: DraftHosts {
        DraftHosts(
            options: { [connections] in connections.shown.map { DraftHostOption(id: $0.id, answers: $0.reach.answers) } },
            resolve: { [weak self] id in
                guard let self, let connection = connections.connection(for: id) else { return nil }
                return DraftHost(
                    id: id, name: connection.name, client: connection.client, projects: self.model(for: connection),
                    ensure: { [weak connection] in connection?.reach.answers == true })
            },
            scratch: { [connections] in connections.connection(for: $0)?.offers?.scratch == true })
    }

    private func newDraft(on connection: HostConnection) -> NewSessionModel {
        let model = NewSessionModel(
            host: connection.client, hostId: connection.id, hostName: connection.name, hosts: draftHosts, offers: .shared, ensureHost: { [weak connection] in connection?.reach.answers == true }, log: log,
            defaults: .shared, projects: self.model(for: connection), bundle: bundle, locale: locale)
        if kept.isEmpty == false {
            model.text = kept
            kept = ""
        }
        return model
    }
}
