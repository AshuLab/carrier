import Foundation

// The Projects page's list, one section for each host (docs/macos/projects.md): the rules over what each host said. The view reads each host (the one in use through the
// app's `ProjectsModel`, the others through a model of their own, as the project sheet does) and `projectHostSections` says what each section draws.

/// What the Projects page knows of one host: how it stands (`host`, a row of the host menu: its name, icon, state and whether it is the one in use), the rows it listed and why it could
/// not be read, if it could not.
public struct ProjectsHostRead: Equatable, Sendable {
    public let host: ServerRow
    /// The host's projects, each with what is known of its disk and, for the host in use, its last activity.
    public var rows: [ProjectRow]
    /// Why the host could not be read (`ProjectsModel.hostProblem`), in words; nil when it answered.
    public var problem: String?
    /// The host is being asked, or has not been asked yet.
    public var reading: Bool
    /// The host has said something at least once (its rows or why not): a read now is a refresh and keeps what it said.
    public var loaded: Bool

    public init(host: ServerRow, rows: [ProjectRow], problem: String? = nil, reading: Bool = false, loaded: Bool = true) {
        (self.host, self.rows, self.problem, self.reading, self.loaded) = (host, rows, problem, reading, loaded)
    }
}

/// What a host's part of the list draws.
public enum ProjectHostState: Equatable, Sendable {
    /// Asked for the first time: skeleton rows, no word of its projects yet.
    case loading
    /// Its rows (`isUpdating` says whether it is being asked again).
    case rows
    /// A server added that does not answer: its projects are not shown.
    case unreachable
    /// It answered and could not give its projects (`line` says why).
    case problem
    /// It has no projects.
    case empty
    /// It has projects and none match the search.
    case noMatch
}

/// One host's part of the list: its heading, and either its rows or why there are none.
public struct ProjectHostSection: Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let icon: HostIcon
    /// The dot of the heading.
    public let tone: ServerTone
    /// What the heading says after the name: "3 projects" while the host is fine, "Reading projects…" the first time, else the state in words ("Cannot reach it").
    public let status: String
    public let state: ProjectHostState
    /// The rows that match, in order.
    public let rows: [ProjectRow]
    /// Why a host that answered could not give its projects (`problem`); nil otherwise.
    public let line: String?
    /// The rows are being read again: the heading says Updating, the rows stay.
    public let isUpdating: Bool
    /// A server added: its problem has a View that goes to Remote Hosts.
    public let isRemote: Bool
    /// The host the app talks to: its sessions are known, and a click on its rows opens them as they are.
    public let isInUse: Bool
    /// This Mac: a folder panel of this Mac can choose where its clones go.
    public let isLocal: Bool

    /// The host's rows say when a session last worked in them only when the sessions are its.
    public var knowsActivity: Bool { isInUse }
}

/// The sections of the list, in the order of `hosts` (This Mac, then each server added): the rows of each, filtered by `query` and ordered by `order`, inside the host.
/// A host asked for the first time is `loading`; one that does not answer, or could not give its projects, has no rows (not the last ones it gave) and says so; one that answered with
/// none says that, or that none match.
public func projectHostSections(
    _ hosts: [ProjectsHostRead], query: String = "", order: ProjectOrder = ProjectOrder(), bundle: Bundle? = nil, locale: Locale = .current
) -> [ProjectHostSection] {
    hosts.map { read in
        let host = read.host
        let down = host.tone == .bad && host.record != nil
        let loading = down == false && read.loaded == false && read.reading
        let failed = down == false && loading == false && read.problem != nil
        let rows = down || loading || failed ? [] : projectList(read.rows, query: query, order: order)
        let state: ProjectHostState =
            down ? .unreachable : loading ? .loading : failed ? .problem : rows.isEmpty ? (read.rows.isEmpty ? .empty : .noMatch) : .rows
        // a host that is stopped, cannot be reached or needs something says its state after the name ("Cannot reach it", the first words of its line); else how many projects it has
        let word = host.detail.components(separatedBy: " · ").first ?? ""
        let needsWord = (host.tone == .bad || host.tone == .attention) && word.isEmpty == false
        let status = needsWord ? word : loading ? Copy.projectsHostReading(bundle: bundle, locale: locale) : Copy.projectsHostCount(count: rows.count, bundle: bundle, locale: locale)
        return ProjectHostSection(
            id: host.id, title: host.title, icon: host.icon, tone: host.tone, status: status, state: state, rows: rows, line: failed ? read.problem : nil,
            isUpdating: state == .rows && read.reading && read.loaded, isRemote: host.record != nil, isInUse: host.isChosen, isLocal: host.choice.isLocal)
    }
}
