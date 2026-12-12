import Foundation

/// One thing that waits for a person right now, as a source sees it.
public struct WaitingItem: Equatable {
    /// Stable while the item stands, so the hub can tell it is the same one next time (a reminder's clock follows it).
    public var key: String
    /// What a reminder says; nil for an item that is only counted. Whether it is repeated is the kind's (`NotificationKind.reminds`).
    public var notification: AppNotification?
    /// What it adds to the Dock badge.
    public var weight: Int

    public init(key: String, notification: AppNotification?, weight: Int = 1) {
        self.key = key
        self.notification = notification
        self.weight = weight
    }
}

/// What a source makes of one input: what just happened, and what waits now.
public struct Reading: Equatable {
    /// What happened since the last input: told once.
    public var events: [AppNotification]
    /// Everything that waits for a person now: counted in the Dock badge and, for a kind that reminds, repeated.
    public var waiting: [WaitingItem]
    /// Key prefixes of items that are not known to have stopped needing attention though they are not in `waiting` (the sessions of a host that does not
    /// answer): their reminder clocks are kept, not started over.
    public var keeping: [String]

    public init(events: [AppNotification] = [], waiting: [WaitingItem] = [], keeping: [String] = []) {
        self.events = events
        self.waiting = waiting
        self.keeping = keeping
    }
}

/// Something that watches a stream of states of the app and works out what to tell: it keeps the last state it saw, compares it with the next and
/// answers with a `Reading`. It knows nothing of switches, quiet hours, sounds or the system's centre: that is the hub's. The first input only
/// seeds (nothing is "new" yet). A source for a new part of the app is one of these and one line that feeds it (`NotificationHub.feed`).
public protocol NotificationSource: AnyObject {
    associatedtype Input
    func observe(_ input: Input) -> Reading
}
