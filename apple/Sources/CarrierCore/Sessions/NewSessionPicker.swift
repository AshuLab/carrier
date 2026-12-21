import Foundation
import Observation

// Where a new session starts on the phone: the project first, from every server that answers, grouped by server (docs/specs/iphone-app.md, story 7). The rules are values, `pickerSections`, which the screen draws;
// `NewSessionPicker` reads each server's projects through its connection and makes the draft of the one the person picks, so a draft starts on the server its project is on and nowhere else.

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

    public init(id: String, name: String, icon: HostIcon = .carrier, answers: Bool, rows: [ProjectRow] = [], loaded: Bool = true, problem: String? = nil, home: String = "") {
        (self.id, self.name, self.icon, self.answers, self.rows, self.loaded, self.problem, self.home) = (id, name, icon, answers, rows, loaded, problem, home)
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
    /// "3 projects", "Reading projects…" or "Not answering".
    public let status: String
    public let answers: Bool
    /// The server's first read is on its way: skeleton rows.
    public let loading: Bool
    public let projects: [PickerProject]
    /// What stands where the projects would: why a server that answers has none, nil when it has some or is not answering.
    public let note: String?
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
        if host.answers == false {
            (status, note) = (Copy.phoneServerNotAnswering(bundle: bundle, locale: locale), nil)
        } else if loading {
            (status, note) = (Copy.projectsHostReading(bundle: bundle, locale: locale), nil)
        } else if let problem = host.problem {
            (status, note) = (Copy.projectsHostProblemTitle(bundle: bundle, locale: locale), problem)
        } else {
            status = Copy.projectsHostCount(count: listed.count, bundle: bundle, locale: locale)
            note = listed.isEmpty ? (offered.isEmpty ? Copy.phoneNewSessionNoProjects(bundle: bundle, locale: locale) : Copy.phoneNewSessionNoMatch(bundle: bundle, locale: locale)) : nil
        }
        return PickerSection(
            id: host.id, name: host.name, icon: host.icon, status: status, answers: host.answers, loading: loading,
            projects: listed.map { PickerProject(host: host.id, hostName: host.name, hostIcon: host.icon, row: $0, home: host.home) }, note: note)
    }
}

/// The projects a session worked in most recently, across the servers that answer, newest first: what the picker puts on top while nothing is searched.
public func recentProjects(_ sections: [PickerSection], limit: Int = 3) -> [PickerProject] {
    let worked = sections.filter(\.answers).flatMap(\.projects).filter { $0.row.lastActive != nil }
    return Array(worked.sorted { ($0.row.lastActive ?? .distantPast) > ($1.row.lastActive ?? .distantPast) }.prefix(limit))
}

/// Reads the projects of every server and makes the draft of the one picked. A server is read through its own connection and `ProjectsModel` (the Mac's rules), once when the picker opens and again on the
/// notices it pushes; a server that does not answer is not asked.
@MainActor @Observable public final class NewSessionPicker {
    public var query = ""
    /// A first message with no project yet (a cancelled preparation gave it back, or the person went back from the write screen): the next draft starts with it.
    @ObservationIgnored private var kept = ""
    @ObservationIgnored private let connections: HostConnections
    /// The one server whose projects are offered, when the person started from its page; nil offers every server's.
    @ObservationIgnored private let only: String?
    /// The picker whose project models this one reads, so what that one has read is here from the start and each server has one model.
    @ObservationIgnored private let shared: NewSessionPicker?
    @ObservationIgnored private var models: [String: ProjectsModel] = [:]
    @ObservationIgnored private let log: (String) -> Void
    @ObservationIgnored private let bundle: Bundle?
    @ObservationIgnored private let locale: Locale

    public init(connections: HostConnections, log: @escaping (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) }, bundle: Bundle? = nil, locale: Locale = .current, only: String? = nil, sharing shared: NewSessionPicker? = nil) {
        (self.connections, self.log, self.bundle, self.locale, self.only, self.shared) = (connections, log, bundle, locale, only, shared)
    }

    private var shown: [HostConnection] { connections.shown.filter { only == nil || $0.id == only } }

    private func model(for connection: HostConnection) -> ProjectsModel {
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
                rows: projectsWithLastActive(model.rows, sessions: sessions, home: model.home), loaded: model.loaded, problem: model.hostProblem, home: model.home)
        }
    }

    public var sections: [PickerSection] { pickerSections(hosts, query: query, bundle: bundle, locale: locale) }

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

    /// Stops following the servers' notices: the picker is closed. Models it shares are left to the picker that owns them.
    public func stop() { models.values.forEach { $0.stopFollowing() } }

    /// Keeps `text` for the next project picked while this picker lives; an empty one lets go of what was kept.
    public func keep(_ text: String) { kept = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : text }

    /// The draft of a new session in `project`, on the server it is on: the project chosen as the Mac's `+` of a workspace does, so its agent, where it works and its base branch are what the project says. `load` and `loadOptions` make it ready.
    public func draft(for project: PickerProject) -> NewSessionModel? {
        guard let connection = connections.connection(for: project.host) else { return nil }
        let model = newDraft(on: connection, hosts: nil)
        model.start(in: project.row.path, host: connection.id)
        model.opened(from: .sessions)
        return model
    }

    /// The server a Scratch session starts on: `wanted` (the server of the latest project) when it answers and has scratch sessions, else the first that does; nil when none does (an older server has none).
    public func scratchHost(preferring wanted: String?) -> String? {
        let able = shown.filter { $0.reach.answers && $0.offers?.scratch == true }.map(\.id)
        return wanted.flatMap { able.contains($0) ? $0 : nil } ?? able.first
    }

    /// The draft of a Scratch session on `host`: no project, a new empty folder the server makes when the first message is sent (`NewSessionModel.startScratch`). Nil when that server cannot start one.
    public func scratchDraft(on host: String) -> NewSessionModel? {
        guard let connection = connections.connection(for: host) else { return nil }
        // the draft decides whether the server offers Scratch through its host rule; this one only ever knows the server it starts on
        let rule = DraftHosts(
            options: { [DraftHostOption(id: connection.id, answers: connection.reach.answers)] }, resolve: { _ in nil },
            scratch: { [weak connection] _ in connection?.offers?.scratch == true })
        let model = newDraft(on: connection, hosts: rule)
        guard model.startScratch(on: host) else { return nil }
        model.opened(from: .sessions)
        return model
    }

    private func newDraft(on connection: HostConnection, hosts: DraftHosts?) -> NewSessionModel {
        let model = NewSessionModel(
            host: connection.client, hostId: connection.id, hosts: hosts, offers: .shared, ensureHost: { [weak connection] in connection?.reach.answers == true }, log: log,
            defaults: .shared, projects: self.model(for: connection), bundle: bundle, locale: locale)
        if kept.isEmpty == false {
            model.text = kept
            kept = ""
        }
        return model
    }
}
