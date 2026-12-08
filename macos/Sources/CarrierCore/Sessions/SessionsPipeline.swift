import Foundation

/// Where each change of a host's sessions goes (docs/adr/server/0078): the status menu, the Mac's keep-awake and the notification watcher (notifications, Dock badge and reminders). The app connects the real pieces
/// (`AppDelegate.watchSessions`); a test brings fakes, so the decisions of this loop are tested end to end and not only the pieces behind it.
@MainActor public struct SessionsPipeline {
    /// What the pipeline reads when it hands the menu the sessions of every host: the rows and how each host stands, now.
    public struct Snapshot {
        public var rows: [SessionRow]
        public var labels: [HostLabel]

        public init(rows: [SessionRow], labels: [HostLabel]) { (self.rows, self.labels) = (rows, labels) }
    }

    private let snapshot: () -> Snapshot
    private let menu: ([SessionRow], [HostLabel]) -> Void
    private let keepAwake: (Int) -> Void
    private let attention: (HostSessions, [HostLabel]) -> Void

    /// `snapshot` is every host's sessions and labels as they are when a change arrives; `menu` takes them, `keepAwake` the count of This Mac's working sessions, `attention` the change itself with the labels
    /// (the notification watcher's `react(toSessions:hosts:)`).
    public init(
        snapshot: @escaping () -> Snapshot, menu: @escaping ([SessionRow], [HostLabel]) -> Void, keepAwake: @escaping (Int) -> Void,
        attention: @escaping (HostSessions, [HostLabel]) -> Void
    ) {
        self.snapshot = snapshot
        self.menu = menu
        self.keepAwake = keepAwake
        self.attention = attention
    }

    /// One change. The menu and the watcher hear every one, those of a host that does not answer too (the menu keeps its last rows flagged; the watcher keeps its last good ones and counts them toward nothing) and
    /// those that say a host is gone or has a new address (`read` false: the watcher forgets it at once). Keep-awake hears only a host that was read, and `keepAwakeWorking` says whether it is its business.
    public func handle(_ change: HostSessions) {
        let now = snapshot()
        menu(now.rows, now.labels)
        if change.read, let working = keepAwakeWorking(for: change) { keepAwake(working) }
        attention(change, now.labels)
    }

    /// Hears each change until the stream ends.
    public func run(_ changes: AsyncStream<HostSessions>) async {
        for await change in changes { handle(change) }
    }
}
