import Foundation

// The list of the sheet that chooses where to work as the person uses it: which row Return takes and what moves it, what Return does, what VoiceOver says of a row and which groups
// are drawn in outline while they are read. The view draws these and holds no rule of its own.

/// The row Return takes. It starts at the state's default, stays on its row while that is listed, so what arrives late never takes its place under the person, and goes back to the
/// default when what is typed changes. What can move it on its own answers the row to scroll to, until the person has moved it.
public struct ProjectSheetHighlight: Equatable, Sendable {
    public private(set) var id: String?
    /// Whether the person has moved it since what is typed last changed.
    public private(set) var moved = false

    public init() {}

    /// What is typed changed.
    public mutating func typed(_ state: ProjectSheetState) { (id, moved) = (state.defaultResult?.id, false) }

    /// ↑ (-1) or ↓ (+1), stopping at the ends; false with nothing to move over.
    public mutating func move(_ step: Int, in state: ProjectSheetState) -> Bool {
        let stops = state.stops
        guard stops.isEmpty == false else { return false }
        let next = id.flatMap(stops.firstIndex(of:)).map { min(max($0 + step, 0), stops.count - 1) } ?? (step > 0 ? 0 : stops.count - 1)
        choose(stops[next])
        return true
    }

    /// The person put it on a row.
    public mutating func choose(_ row: String) { (id, moved) = (row, true) }

    /// What is listed changed, or the list is drawn again.
    @discardableResult public mutating func listed(_ state: ProjectSheetState) -> String? {
        if id.map(state.stops.contains) != true { id = state.defaultResult?.id }
        return moved ? nil : id
    }

    /// The projects of the host the sheet acts on were read for the first time: until then the default could not be among them (the draft's folder is one).
    @discardableResult public mutating func projectsRead(_ state: ProjectSheetState) -> String? {
        guard moved == false else { return nil }
        id = state.defaultResult?.id
        return id
    }
}

/// What Return does on the list.
public enum ProjectSheetReturn: Equatable, Sendable {
    case showAll
    case activate(ProjectSheetResult)
    case openFolder
    case newProject(String)
    case clearSearch
    case nothing
}

extension ProjectSheetState {
    /// With the highlight on `row`: that row, else the default one, else the first thing the empty list offers.
    public func onReturn(highlighted row: String?) -> ProjectSheetReturn {
        if row == Self.showAllStop, allRepositoriesCount != nil { return .showAll }
        if let item = items.first(where: { $0.id == row }) ?? defaultResult { return .activate(item) }
        switch empty {
        case .nothing: return .openFolder
        case .noMatch(let name?): return .newProject(name)
        case .noMatch: return .clearSearch
        case .noProjects, nil: return .nothing
        }
    }

    /// What VoiceOver says when ↑ or ↓ reach `stop`: the keyboard stays in the field, so nothing else would say it.
    public func spoken(_ stop: String, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        if stop == Self.showAllStop { return allRepositoriesCount.map { Copy.projectsSheetShowAll(count: $0, bundle: bundle, locale: locale) } }
        return items.first { $0.id == stop }?.accessibilityLabel(bundle: bundle, locale: locale)
    }

    /// A typed path answers for itself, so nothing is waited for under it.
    private var isPath: Bool { expandedSheetPath(query, home: "") != nil }

    private func lists(_ kind: ProjectSheetSection.Kind) -> Bool { sections.contains { $0.kind == kind } }

    /// Whether rows in outline keep the projects' place: a host is still being asked for its projects (`pending`) and none is listed.
    public func outlinesProjects(pending: Bool) -> Bool { pending && isPath == false && lists(.projects) == false }

    /// Whether the GitHub group is drawn: it has rows or a problem, or repositories are still on their way (`loading`).
    public func showsGithub(loading: Bool) -> Bool { lists(.repos) || notice != nil || (loading && isPath == false) }

    /// Whether that group is in outline: none of them listed yet, with none read (`read`) or nothing else listed for what is typed.
    public func outlinesRepositories(loading: Bool, read: Int) -> Bool { loading && isPath == false && lists(.repos) == false && (read == 0 || sections.isEmpty) }
}
