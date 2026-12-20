import Foundation

// What the iPhone's floating tab bar and its Servers and Projects tabs say, as values the views draw: whether the Servers icon carries the amber dot, the Servers summary line and each project's
// sessions.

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

/// The active (not archived) sessions of a project's server whose base folder is the project's folder, written with `~` or a trailing slash or not: what the project's count and its list of sessions are made of.
public func sessionsOfProject(_ project: PickerProject, in sessions: [SessionRow]) -> [SessionRow] {
    let folder = hostFolder(project.row.path, home: project.home)
    return sessions.filter { $0.host == project.host && $0.archived == false && hostFolder($0.base, home: project.home) == folder }
}

/// How many sessions each project of `sections` has, by `PickerProject.id`.
public func projectCounts(_ sections: [PickerSection], sessions: [SessionRow]) -> [String: Int] {
    var counts: [String: Int] = [:]
    for project in sections.flatMap(\.projects) { counts[project.id] = sessionsOfProject(project, in: sessions).count }
    return counts
}
