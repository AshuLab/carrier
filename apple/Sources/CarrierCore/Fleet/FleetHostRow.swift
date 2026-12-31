import Foundation

/// How the Fleet of one host goes, in a line, and what can be asked of it: a row of the sheet of hosts and of the host's own page.
public struct FleetHostRow: Equatable, Identifiable, Sendable {
    public var id: String { host.id }
    public var host: HostLabel
    public var line: String
    /// Something there is for the person to look at.
    public var attention = false
    /// `pause` or `resume`; nil when nothing can be asked of it from here.
    public var command: Command?

    public init(_ host: FleetHost, bundle: Bundle? = nil, locale: Locale = .current) {
        self.host = host.label
        switch host.state {
        case .incompatible?: (line, attention) = (Copy.phoneFleetUnreadableLine(bundle: bundle, locale: locale), true)
        case .stopped? where host.hasFleet: line = Copy.phoneFleetRowStopped(bundle: bundle, locale: locale)
        case .stopped?: line = host.setUp == nil ? Copy.phoneServerChecking(bundle: bundle, locale: locale) : Copy.phoneFleetRowNone(bundle: bundle, locale: locale)
        case .running(let snapshot)?:
            let waiting = snapshot.epics.count { $0.needsYou }
            var parts = [snapshot.isStopping ? Copy.sidebarStopping(bundle: bundle, locale: locale) : snapshot.paused ? Copy.sidebarPaused(bundle: bundle, locale: locale) : nil]
            if snapshot.problem != nil { parts.append(Copy.phoneFleetRowProblem(bundle: bundle, locale: locale)) }
            if waiting > 0 { parts.append(Copy.phoneFleetWaiting(count: waiting, bundle: bundle, locale: locale)) }
            if snapshot.runningEpics > 0 { parts.append(Copy.phoneMenuEpics(count: snapshot.runningEpics, bundle: bundle, locale: locale)) }
            let said = parts.compactMap { $0 }
            line = said.isEmpty ? Copy.phoneFleetRowIdle(bundle: bundle, locale: locale) : said.joined(separator: " · ")
            attention = waiting > 0 || snapshot.problem != nil
            // stopping takes nothing new already
            command = snapshot.isStopping ? nil : snapshot.paused ? .resume : .pause
        case .unreachable?: line = Copy.phoneServerNotAnswering(bundle: bundle, locale: locale)
        case nil: line = host.mode == .away ? Copy.phoneServerNotAnswering(bundle: bundle, locale: locale) : Copy.phoneServerChecking(bundle: bundle, locale: locale)
        }
    }
}
