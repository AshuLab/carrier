import Foundation

/// A desktop notification a program asked for in a pane (OSC 9, OSC 777), with where the pane is.
public struct TerminalNoticeInput: Equatable {
    public var owner: TerminalOwner
    public var pane: UUID
    /// What the person calls the pane (its title), for a notice that has none of its own.
    public var name: String
    public var notice: TerminalNotice

    public init(owner: TerminalOwner, pane: UUID, name: String, notice: TerminalNotice) {
        (self.owner, self.pane, self.name, self.notice) = (owner, pane, name, notice)
    }
}

/// What the programs in the terminals ask to tell. The text comes from a program, so it is cleaned (no control characters, a bounded length) and a
/// pane that asks again within `interval` is not told again: a loop that prints the sequence cannot flood the Notification Center. A notice with
/// no text says nothing. It keeps no state of what waits, so it never counts in the badge nor reminds.
public final class TerminalNotificationSource: NotificationSource {
    public static let interval: TimeInterval = 1
    public static let titleLimit = 80
    public static let bodyLimit = 300

    private let now: () -> Date
    private let bundle: Bundle?
    private let locale: Locale
    private var lastTold: [UUID: Date] = [:]

    public init(now: @escaping () -> Date = Date.init, bundle: Bundle? = nil, locale: Locale = .current) {
        self.now = now
        self.bundle = bundle
        self.locale = locale
    }

    public func observe(_ input: TerminalNoticeInput) -> Reading {
        let title = Self.clean(input.notice.title, limit: Self.titleLimit)
        let body = Self.clean(input.notice.body, limit: Self.bodyLimit)
        let time = now()
        lastTold = lastTold.filter { time.timeIntervalSince($0.value) < Self.interval }
        guard title.isEmpty == false || body.isEmpty == false, lastTold[input.pane] == nil else { return Reading() }
        lastTold[input.pane] = time
        let name = Self.clean(input.name, limit: Self.titleLimit)
        let shown = title.isEmpty ? (name.isEmpty ? Copy.notificationTerminalFallbackTitle(bundle: bundle, locale: locale) : name) : title
        return Reading(events: [AppNotification(.terminalNotice, title: shown, body: body, subject: .terminal(owner: input.owner, pane: input.pane))])
    }

    /// One line of printable text: control characters become spaces, runs of spaces one, and past `limit` it ends in an ellipsis.
    static func clean(_ text: String, limit: Int) -> String {
        let flat = String(String.UnicodeScalarView(text.unicodeScalars.map { $0.properties.generalCategory == .control ? " " : $0 }))
        let line = flat.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        return line.count > limit ? String(line.prefix(limit - 1)) + "…" : line
    }
}
