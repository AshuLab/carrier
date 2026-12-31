import CoreGraphics
import Foundation

// The iPhone's side menu, as values the views draw: when a drag is the menu's, where it settles, and what it says of the hosts.

/// How wide the strip at the left edge is where a drag opens the menu. Narrow, since a row's own swipe starts anywhere.
public let sideMenuEdge: CGFloat = 24

/// Whether a drag that starts `x` points from the left edge moves the menu: any sideways one while it is open, and while it is closed one to the right from the edge.
public func sideMenuTakesDrag(open: Bool, canOpen: Bool, x: CGFloat, velocity: CGVector) -> Bool {
    guard abs(velocity.dx) > abs(velocity.dy) else { return false }
    return open || (canOpen && x <= sideMenuEdge && velocity.dx > 0)
}

/// Whether the menu ends open when the finger leaves it at `progress` (0 closed, 1 open), going at `velocity` menu widths a second: by where it would be a moment later, so a quick flick is enough.
public func sideMenuEndsOpen(progress: CGFloat, velocity: CGFloat) -> Bool { progress + velocity * 0.18 > 0.5 }

/// The line under the menu's title: "2 hosts connected", or "1 of 2 connected" while one is not.
public func sideMenuHostsLine(_ standings: [ServerStanding], bundle: Bundle? = nil, locale: Locale = .current) -> String {
    let connected = standings.count { if case .connected = $0 { true } else { false } }
    return connected == standings.count
        ? Copy.phoneMenuAllConnected(count: connected, bundle: bundle, locale: locale)
        : Copy.phoneMenuSomeConnected(connected: "\(connected)", total: "\(standings.count)", bundle: bundle, locale: locale)
}

/// The line of a host in the menu: how many sessions work on it and how many `epics` its Fleet runs, or what is wrong.
public func sideMenuHostLine(_ standing: ServerStanding, host: String, sessions: [SessionRow], epics: Int = 0, now: Date = Date(), bundle: Bundle? = nil, locale: Locale = .current) -> String {
    guard case .connected = standing else { return standing.words(now: now, bundle: bundle, locale: locale) }
    let working = sessions.count { $0.host == host && $0.archived == false && $0.status == .working }
    let parts = [
        working > 0 || epics == 0 ? Copy.phoneMenuWorking(count: working, bundle: bundle, locale: locale) : nil,
        epics > 0 ? Copy.phoneMenuEpics(count: epics, bundle: bundle, locale: locale) : nil,
    ]
    return parts.compactMap { $0 }.joined(separator: " · ")
}
