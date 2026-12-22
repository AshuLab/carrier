import Foundation

/// How a host stands for the lists that show it (docs/adr/server/0078): it answers, its first read is on its way, or it does not answer and its rows are the last good ones.
public enum HostStatus: Equatable, Sendable {
    case connected, reading, notAnswering
}

/// What the sidebar, the Sessions home and the palette need to draw a host beside its sessions: its name and icon, how it stands and when its rows were last read.
/// Built from the host connections (`AllSessions.labels`); This Mac is always first, then the registry's order.
public struct HostLabel: Equatable, Identifiable, Sendable {
    /// `ServerChoice.id`.
    public let id: String
    public var name: String
    public var icon: HostIcon
    public var status: HostStatus
    /// When the rows it holds were read; nil while none was.
    public var answeredAt: Date?
    /// The person hid this server from the sessions' list (`ServerRecord.hidden`); its connection stays.
    public var hidden: Bool
    /// Why the server does not answer when the person can do something about it: it wants a token, it blocked this device, or its protocol is not one the app speaks (`ServerStanding.needsToken`, `.blocked`, `.needsUpdate`); nil otherwise.
    /// Only the iPhone's lists say it (`phoneStatusText`): the Mac's keep "not answering".
    public var problem: ServerStanding?

    public init(id: String, name: String, icon: HostIcon = .carrier, status: HostStatus = .connected, answeredAt: Date? = nil, hidden: Bool = false, problem: ServerStanding? = nil) {
        (self.id, self.name, self.icon, self.status, self.answeredAt, self.hidden, self.problem) = (id, name, icon, status, answeredAt, hidden, problem)
    }

    /// This Mac, where the person is: its rows carry no pill.
    public var isLocal: Bool { id == ServerChoice.thisMacID }

    /// Whether its rows are the last good ones and not what it says now.
    public var notAnswering: Bool { status == .notAnswering }

    /// What a header says beside the name when the host is not connected: "reading…", "not answering · 2 minutes ago"; nil while it answers.
    public func statusText(now: Date = Date(), bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        switch status {
        case .connected: nil
        case .reading: Copy.hostReading(bundle: bundle, locale: locale)
        case .notAnswering:
            if let answeredAt, now.timeIntervalSince(answeredAt) >= 60 {
                Copy.hostNotAnsweringSince(when: spokenAge(answeredAt, now: now, locale: locale), bundle: bundle, locale: locale)
            } else {
                Copy.hostNotAnswering(bundle: bundle, locale: locale)
            }
        }
    }

    /// What a header says beside the name on the iPhone: the problem the person can fix ("Needs a token", "Server needs an update") before the status.
    public func phoneStatusText(now: Date = Date(), bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        problem?.words(now: now, bundle: bundle, locale: locale) ?? statusText(now: now, bundle: bundle, locale: locale)
    }

    /// What the strip says while the sections by host are not there to say it: "Mac Studio is not answering · last rows 2 minutes ago".
    public func stripText(now: Date = Date(), bundle: Bundle? = nil, locale: Locale = .current) -> String {
        if let answeredAt, now.timeIntervalSince(answeredAt) >= 60 {
            Copy.hostStripSince(name: name, when: spokenAge(answeredAt, now: now, locale: locale), bundle: bundle, locale: locale)
        } else {
            Copy.hostStrip(name: name, bundle: bundle, locale: locale)
        }
    }

    /// What the filter popover says at the right of the host: "not answering", "reading…"; nil while it answers.
    public func filterNote(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        switch status {
        case .connected: nil
        case .reading: Copy.hostReading(bundle: bundle, locale: locale)
        case .notAnswering: Copy.hostNotAnswering(bundle: bundle, locale: locale)
        }
    }

    /// The host's status from what its connection answered; `stale` is the last read that failed.
    public static func status(reach: HostReach, stale: Bool) -> HostStatus {
        if stale { return .notAnswering }
        switch reach {
        case .connected: return .connected
        case .reading: return .reading
        case .unreachable, .refused, .blocked, .sessionsDown, .differentVersion: return .notAnswering
        }
    }
}

extension Array where Element == HostLabel {
    /// Whether the app has more than one host: only then does a window, a menu or a banner say anything about hosts.
    public var severalHosts: Bool { count > 1 }
}

/// The host a session started from the `+` of a sidebar group goes to: the host of the group's rows, when it answers. A group of a host that does not answer has no `+` (nil), and every other host's group has one.
public func hostForNewSession(in group: [SessionRow], hosts: [HostLabel]) -> String? {
    guard let host = group.first?.host else { return nil }
    return hosts.contains { $0.id == host && $0.status == .connected } ? host : nil
}
