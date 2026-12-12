import Foundation

// The sidebar's Sessions list when the app has more than one host (docs/adr/server/0078): the sort that makes a section of each host, the folded and hidden hosts the
// person keeps, and the list as plain values. With one host none of it shows: `effectiveSessionSort` never takes By host and the layout is the groups of today.

/// The sort the window uses. The person's choice wins, and is kept (`SidebarStore.sessionSortChoice`, shared with the Sessions home); with none yet and more than one host
/// the sections of each host are the order, and with one host By host is never taken: a stored one reads as By workspace.
public func effectiveSessionSort(chosen: SessionSort?, hostCount: Int) -> SessionSort {
    switch chosen {
    case nil: hostCount > 1 ? .host : .workspace
    case .host?: hostCount > 1 ? .host : .workspace
    case let sort?: sort
    }
}

/// The sorts a menu offers: By host first, only while there is more than one host.
public func offeredSessionSorts(hostCount: Int) -> [SessionSort] {
    SessionSort.allCases.filter { $0 != .host || hostCount > 1 }
}

/// The host ids of a stored set (`Preference.sidebarFoldedHosts`, `Preference.sidebarHiddenHosts`), joined by commas; a host id never holds one.
public func hostIds(_ stored: String) -> Set<String> { Set(stored.split(separator: ",").map(String.init)) }

/// The string to store for these host ids.
public func storedHostIds(_ ids: Set<String>) -> String { ids.sorted().joined(separator: ",") }

/// How a host's color is drawn in the sidebar's By host order (`Preference.sidebarHostStyle`, its own setting and not the Terminal's group style): on the header's row alone, or as one box
/// around the header and everything under it. A host that was given no color has neither.
public enum HostStyle: String, CaseIterable, Codable, Sendable {
    case header
    case box

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        Copy.hostStyle(style: self == .header ? .header : .other, bundle: bundle, locale: locale)
    }
}

/// The colors the person gave the hosts (`Preference.sidebarHostColors`), by host id, as `host=color` pairs joined by commas; a host id never holds either. The color is the client's: it is
/// not part of the server or of `servers.json`, and it is one of the 15 named colors of `HostColor`, 13 of them the names an account has. A pair that is not one
/// (no `=`, an empty id, a color the app does not know) is ignored, and the last of two for one host wins.
public func hostColors(_ stored: String) -> [String: HostColor] {
    var colors: [String: HostColor] = [:]
    for pair in stored.split(separator: ",") {
        let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].isEmpty == false, let color = HostColor(rawValue: String(parts[1])) else { continue }
        colors[String(parts[0])] = color
    }
    return colors
}

/// The string to store for these colors, in the order of the host ids.
public func storedHostColors(_ colors: [String: HostColor]) -> String {
    colors.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value.rawValue)" }.joined(separator: ",")
}

/// One host's section of the list, in the By host order.
public struct HostSection: Equatable, Identifiable {
    public var host: HostLabel
    /// Its sessions by workspace as the sort of today does; none while it is folded.
    public var groups: [SessionGroup]
    /// Whether it is folded and shows only its header: what the person asked, which a search or a filter overrides.
    public var folded: Bool
    /// A folded host that answers and holds a session that waits for the person: its header shows a small orange dot, with no number, so folding does not hide a "Needs you". A host that
    /// does not answer never does, since what it last said is no news, and a muted one never does either.
    public var attention: Bool
    /// Whether its notifications are muted (`notify.mutedHosts`): its header says so quietly. Never This Mac.
    public var muted = false
    public var id: String { host.id }

    /// Its sessions in the order it draws them.
    public var rows: [SessionRow] { groups.flatMap(\.rows) }
}

/// The Sessions list as the sidebar draws it.
public struct SidebarSessions: Equatable {
    /// The pinned sessions of every host, in one group on top, in whatever order.
    public var pinned: SessionGroup?
    /// By host: a section for each host that is not hidden and, while a search or a filter is on, has something to show. Empty in every other order.
    public var hosts: [HostSection] = []
    /// The other orders: the groups of the sort, hosts mixed (the rows of a remote host carry a pill). Empty by host.
    public var groups: [SessionGroup] = []
    /// The hosts the person hid from the sidebar: the row "1 host hidden · Show" at the end names how many.
    public var hidden: [HostLabel] = []
    /// The hosts that do not answer, for a strip at the end while the sections by host are not there to say it.
    public var notAnswering: [HostLabel] = []
    /// How many sessions the list shows or would show if its sections were open: what says "no match".
    public var shown = 0

    /// Every session the list draws, in the order it draws them (the shortcuts to the next and the previous session walk it).
    public var rows: [SessionRow] { (pinned?.rows ?? []) + hosts.flatMap(\.rows) + groups.flatMap(\.rows) }
}

/// The Sessions list for the sidebar. `sort` is the effective one (`effectiveSessionSort`). Hidden hosts leave the list in every order; a search or a filter is applied before anything
/// is counted, and a host with nothing that matches has no section while one is on; fold is ignored then. Pinned sessions of every host form one group on top, each row said by
/// the host's pill, and are not inside the host sections.
public func sidebarSessions(
    _ rows: [SessionRow], hosts: [HostLabel], by sort: SessionSort, query: String = "", filter: SessionFilter = SessionFilter(), pinned: Set<SessionKey> = [],
    folded: Set<String> = [], hidden: Set<String> = [], muted: Set<String> = [], now: Date = Date(), calendar: Calendar = .current, bundle: Bundle? = nil, locale: Locale = .current
) -> SidebarSessions {
    let multiple = hosts.count > 1
    let mutedIds = mutedHosts(muted, among: hosts)
    let hiddenHosts = multiple ? hosts.filter { hidden.contains($0.id) } : []
    let hiddenIds = Set(hiddenHosts.map(\.id))
    let visible = rows.filter { hiddenIds.contains($0.host) == false }
    let narrowing = filter.count > 0 || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    let listed = matching(visible.filter(\.listed).filter(filter.matches), query, hosts: hosts)
    var list = SidebarSessions(hidden: hiddenHosts, shown: listed.count)
    list.pinned = newestFirst(Copy.sessionGroupPinned(bundle: bundle, locale: locale), listed.filter { pinned.contains($0.key) })
    let rest = listed.filter { pinned.contains($0.key) == false }
    let order = multiple ? sort : (sort == .host ? .workspace : sort)
    if order == .host {
        for host in hosts where hiddenIds.contains(host.id) == false {
            let mine = rest.filter { $0.host == host.id }
            // while narrowing, a host with nothing to show leaves (a pinned session of it that matches is shown on top)
            if narrowing && mine.isEmpty { continue }
            let isFolded = folded.contains(host.id) && narrowing == false
            let waiting = host.status == .connected && listed.contains { $0.host == host.id && $0.state == .waiting }
            list.hosts.append(HostSection(
                host: host, groups: isFolded ? [] : ordered(mine, by: .workspace, now: now, calendar: calendar, bundle: bundle, locale: locale), folded: isFolded,
                attention: isFolded && waiting && mutedIds.contains(host.id) == false, muted: mutedIds.contains(host.id)
            ))
        }
    } else {
        list.groups = ordered(rest, by: order, now: now, calendar: calendar, bundle: bundle, locale: locale)
        list.notAnswering = hosts.filter { $0.notAnswering && hiddenIds.contains($0.id) == false }
    }
    return list
}

/// The rows whose title, workspace or agent contain `query` ignoring case, or, with more than one host, whose host's name does.
func matching(_ rows: [SessionRow], _ query: String, hosts: [HostLabel] = []) -> [SessionRow] {
    let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
    let names = hosts.count > 1 ? Dictionary(hosts.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first }) : [:]
    return rows.filter { row in
        query.isEmpty || ([row.title, row.workspace, row.agent] + [names[row.host]].compactMap { $0 }).contains { $0.localizedCaseInsensitiveContains(query) }
    }
}

/// What the sidebar keeps of its hosts (docs/adr/server/0078), beside the rest of `SidebarStore`.
extension SidebarStore {
    /// The sort the person chose, nil while none was: with none and more than one host the sessions are By host (`effectiveSessionSort`).
    public var sessionSortChoice: SessionSort? {
        preferences.isStored(Preference.sidebarSessionSort) ? preferences.value(Preference.sidebarSessionSort) : nil
    }

    /// The sort the window uses with `hostCount` hosts.
    public func effectiveSessionSort(hostCount: Int) -> SessionSort { CarrierCore.effectiveSessionSort(chosen: sessionSortChoice, hostCount: hostCount) }

    /// The hosts folded to their header in By host, by host id.
    public var foldedHosts: Set<String> {
        get { hostIds(preferences.value(Preference.sidebarFoldedHosts)) }
        nonmutating set { preferences.store(storedHostIds(newValue), for: Preference.sidebarFoldedHosts) }
    }

    /// The hosts the person hid from the sidebar, by host id.
    public var hiddenHosts: Set<String> {
        get { hostIds(preferences.value(Preference.sidebarHiddenHosts)) }
        nonmutating set { preferences.store(storedHostIds(newValue), for: Preference.sidebarHiddenHosts) }
    }

    /// The color each host was given, by host id (This Mac's included): none for a host that was never given one. Garbled stored values are ignored.
    public var hostColors: [String: HostColor] {
        get { CarrierCore.hostColors(preferences.value(Preference.sidebarHostColors)) }
        nonmutating set { preferences.store(storedHostColors(newValue), for: Preference.sidebarHostColors) }
    }
}
