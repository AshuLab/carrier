import Foundation

/// How long a Needs attention waits before it notifies again; the person's choice in Settings.
public enum ReminderInterval: Int, CaseIterable {
    case never = 0, quarterHour = 900, hour = 3600

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .never: Copy.notificationsReminderNever(bundle: bundle, locale: locale)
        case .quarterHour: Copy.notificationsReminderQuarterHour(bundle: bundle, locale: locale)
        case .hour: Copy.notificationsReminderHour(bundle: bundle, locale: locale)
        }
    }
}

/// What the person decided about notifications, read each time it is needed so a change takes effect at once: which kinds are on, whether a banner
/// plays a sound, the quiet hours, whether the Dock shows a badge and how often to remind. Nothing here knows what is notified or how it is shown.
public struct NotificationPolicy {
    public var isEnabled: (NotificationKind) -> Bool
    public var sound: () -> Bool
    public var quietHours: () -> QuietHours
    public var showsBadge: () -> Bool
    public var reminder: () -> ReminderInterval

    /// Everything on, no quiet hours and no reminders: what a test starts from.
    public init(
        isEnabled: @escaping (NotificationKind) -> Bool = { _ in true }, sound: @escaping () -> Bool = { true },
        quietHours: @escaping () -> QuietHours = { QuietHours() }, showsBadge: @escaping () -> Bool = { true },
        reminder: @escaping () -> ReminderInterval = { .never }
    ) {
        self.isEnabled = isEnabled
        self.sound = sound
        self.quietHours = quietHours
        self.showsBadge = showsBadge
        self.reminder = reminder
    }

    /// The person's own: each kind follows its switch in Settings (a kind with none is always on).
    public static func preferences(_ make: @escaping () -> AppPreferences = { AppPreferences() }) -> NotificationPolicy {
        NotificationPolicy(
            isEnabled: { kind in kind.preference.map { make().value($0) } ?? true }, sound: { make().notifiesWithSound },
            quietHours: { make().quietHours }, showsBadge: { make().showsDockBadge }, reminder: { make().reminderInterval })
    }
}

/// Which of the items that still need attention (by key) are due a reminder at `now`: those whose last notification is at least `every` old. An item
/// with no last notification yet is not due (its first one is still to come), one that is not in `needing` any more is not either, and with `.never`
/// nothing is.
public func remindersDue(needing: Set<String>, lastNotified: [String: Date], every: ReminderInterval, now: Date) -> [String] {
    guard every != .never else { return [] }
    return needing.filter { key in lastNotified[key].map { now.timeIntervalSince($0) >= TimeInterval(every.rawValue) } ?? false }.sorted()
}
