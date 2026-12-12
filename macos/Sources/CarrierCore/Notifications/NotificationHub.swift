import Foundation

/// Where notifications go; the app's is the system's notification centre (`Carrier/Platform/SystemNotificationCentre.swift`).
public protocol NotificationCentre {
    func post(_ notifications: [AppNotification])
    /// Settings' "Send a test": shown even after a denial, since the person may have just allowed it.
    func sendTest()
}

/// The one place every notification of the app goes through. A part of the app that has something to say calls `post`; a source that watches a stream
/// of states is fed with `feed`. The hub applies the person's policy (is the kind on, is it quiet hours, does it play a sound), keeps what waits for a
/// person (the Dock badge and the reminders) and hands what is left to the centre. It knows what a notification is, not where it came from.
///
///     source ──observe──▶ Reading ──┐                          ┌─▶ NotificationCentre (the system's)
///     any part of the app ──post────────┴─▶ NotificationHub ───────┤
///                                           policy · waiting       └─▶ Dock badge
public final class NotificationHub {
    private let centre: NotificationCentre
    private let policy: NotificationPolicy
    private let setBadge: (Int) -> Void
    private let now: () -> Date
    /// How reminders due at once are put together before they are posted (a host that comes back with many waiting says it once).
    private let grouping: ([AppNotification]) -> [AppNotification]
    /// What waits for a person, by the source that said it, so a source's next answer replaces its last.
    private var waiting: [ObjectIdentifier: [WaitingItem]] = [:]
    /// What each source asked to keep the clocks of (`Reading.keeping`).
    private var keeping: [ObjectIdentifier: [String]] = [:]
    /// When each item that needs attention (by key) last notified, or was first seen needing it.
    private var lastNotified: [String: Date] = [:]

    public init(centre: NotificationCentre, policy: NotificationPolicy = NotificationPolicy(), setBadge: @escaping (Int) -> Void = { _ in }, now: @escaping () -> Date = Date.init,
        grouping: @escaping ([AppNotification]) -> [AppNotification] = { $0 }
    ) {
        self.centre = centre
        self.grouping = grouping
        self.policy = policy
        self.setBadge = setBadge
        self.now = now
    }

    /// Something happened that the person should hear of, from anywhere in the app.
    public func post(_ notification: AppNotification) {
        post([notification])
    }

    /// The same for several at once: the kinds that are off are left out, the rest are stamped with the sound and the quiet hours and sent.
    public func post(_ notifications: [AppNotification]) {
        let quiet = policy.quietHours().contains(now())
        let sound = policy.sound() && quiet == false
        let due = notifications.filter { policy.isEnabled($0.kind) }.map { notification -> AppNotification in
            var made = notification
            made.sound = sound && notification.kind.playsSound
            made.quiet = quiet
            return made
        }
        if due.isEmpty == false { centre.post(due) }
    }

    /// Gives `input` to `source` and takes what it makes of it: its events are posted, what waits is kept for the badge and the reminders.
    public func feed<Source: NotificationSource>(_ source: Source, _ input: Source.Input) {
        let observation = source.observe(input)
        waiting[ObjectIdentifier(source)] = observation.waiting
        keeping[ObjectIdentifier(source)] = observation.keeping
        refreshBadge()
        post(observation.events)
        track()
    }

    /// The Dock badge: what waits for a person now, or none while the switch is off. Also called when the switch changes.
    public func refreshBadge() {
        setBadge(policy.showsBadge() ? waiting.values.joined().reduce(0) { $0 + $1.weight } : 0)
    }

    /// Called by the app's timer: notifies again, as the original would be, whatever still needs attention for the interval.
    public func remind() {
        track()
        let needing = needing()
        let due = remindersDue(needing: Set(needing.keys), lastNotified: lastNotified, every: policy.reminder(), now: now())
        guard due.isEmpty == false else { return }
        for key in due { lastNotified[key] = now() }
        post(grouping(due.compactMap { needing[$0] }))
    }

    /// What still needs attention now, by key, for the kinds that remind and are on.
    private func needing() -> [String: AppNotification] {
        var found: [String: AppNotification] = [:]
        for item in waiting.values.joined() {
            if let notification = item.notification, notification.kind.reminds, policy.isEnabled(notification.kind) { found[item.key] = notification }
        }
        return found
    }

    /// Forgets what stopped needing attention and starts the clock of what began to: the original notification, when there was one, is posted in the
    /// same call.
    private func track() {
        let needing = needing()
        let kept = keeping.values.joined()
        lastNotified = lastNotified.filter { entry in needing[entry.key] != nil || kept.contains { entry.key.hasPrefix($0) } }
        for key in needing.keys where lastNotified[key] == nil { lastNotified[key] = now() }
    }
}
