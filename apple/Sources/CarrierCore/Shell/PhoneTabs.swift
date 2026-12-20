import Foundation

// What the iPhone's floating tab bar and its Servers and Projects tabs say, as values the views draw: whether the Servers icon carries the amber dot, the Servers summary line and each project's
// sessions with how many need the person.

/// Whether a server needs the person (it does not answer, wants a token, or speaks another protocol): the amber dot on the Servers icon, so a server that fails shows on every tab.
public func serversNeedAttention(_ standings: [ServerStanding]) -> Bool { standings.contains { $0.needsAttention } }

/// The line under the Servers title: "4 servers · 1 not answering · 1 needs a token"; what nobody has is left out.
public func serversSummary(_ standings: [ServerStanding], bundle: Bundle? = nil, locale: Locale = .current) -> String {
    var notAnswering = 0, needsToken = 0, needsUpdate = 0
    for standing in standings {
        switch standing {
        case .notAnswering, .sessionsDown: notAnswering += 1
        case .needsToken: needsToken += 1
        case .needsUpdate: needsUpdate += 1
        case .checking, .connected: break
        }
    }
    return [
        Copy.phoneServersSummaryCount(count: standings.count, bundle: bundle, locale: locale),
        notAnswering > 0 ? Copy.phoneServersSummaryNotAnswering(count: notAnswering, bundle: bundle, locale: locale) : nil,
        needsToken > 0 ? Copy.phoneServersSummaryNeedsToken(count: needsToken, bundle: bundle, locale: locale) : nil,
        needsUpdate > 0 ? Copy.phoneServersSummaryNeedsUpdate(count: needsUpdate, bundle: bundle, locale: locale) : nil,
    ].compactMap { $0 }.joined(separator: " · ")
}

/// How many sessions a project has and how many of them wait for the person.
public struct ProjectCounts: Equatable, Sendable {
    public var sessions = 0
    public var needYou = 0

    public init(sessions: Int = 0, needYou: Int = 0) { (self.sessions, self.needYou) = (sessions, needYou) }
}

/// The counts of every project of `sections`, by `PickerProject.id`: the active (not archived) sessions of its server whose base folder is the project's folder, written with `~` or a trailing slash or not.
public func projectCounts(_ sections: [PickerSection], sessions: [SessionRow]) -> [String: ProjectCounts] {
    var counts: [String: ProjectCounts] = [:]
    let byHost = Dictionary(grouping: sessions.filter { $0.archived == false }, by: \.host)
    for section in sections {
        for project in section.projects {
            let folder = hostFolder(project.row.path, home: project.home)
            let own = (byHost[section.id] ?? []).filter { hostFolder($0.base, home: project.home) == folder }
            counts[project.id] = ProjectCounts(sessions: own.count, needYou: own.filter(\.needsPerson).count)
        }
    }
    return counts
}

/// The line under the Projects title: "7 projects · 2 servers", the projects listed and the servers that list them.
public func projectsSubtitle(_ sections: [PickerSection], bundle: Bundle? = nil, locale: Locale = .current) -> String {
    Copy.phoneProjectsSubtitle(projects: sections.reduce(0) { $0 + $1.projects.count }, servers: sections.count, bundle: bundle, locale: locale)
}
