import Foundation

/// Whether a new state is worth publishing to the window over the one it shows. Today any difference is, `now` included (the engine moves it at every poll); a later change narrows it.
public func publishes(_ new: ConnectionState, over old: ConnectionState?) -> Bool { new != old }

public enum ConnectionState: Equatable, Sendable {
    case stopped
    /// A remote host did not answer, so nobody knows what its engine does.
    case unreachable
    /// `update` says which side to update when the cause is the protocol; nil for a snapshot this app cannot read.
    case incompatible(update: String?)
    case running(PanelSnapshot)

    /// The one line the menu shows.
    public func menuLine(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .stopped, .unreachable: return Copy.connectionStopped(bundle: bundle, locale: locale)
        case .incompatible: return Copy.connectionIncompatible(bundle: bundle, locale: locale)
        case .running(let snapshot):
            if snapshot.isStopping { return menuStatus(bundle: bundle, locale: locale).title + " · " + (menuStatus(bundle: bundle, locale: locale).detail ?? "") }
            return Copy.connectionRunningLine(epics: snapshot.epics.count, busy: snapshot.slots.busy, total: snapshot.slots.total, bundle: bundle, locale: locale)
        }
    }

    public enum MenuTone: Equatable { case stopped, running, attention }

    /// The menu's heading: a bold title, a quieter detail, and the colour of the dot beside them.
    public func menuStatus(bundle: Bundle? = nil, locale: Locale = .current) -> (title: String, detail: String?, tone: MenuTone) {
        switch self {
        case .stopped, .unreachable: return (Copy.connectionStopped(bundle: bundle, locale: locale), nil, .stopped)
        case .incompatible(let update): return (Copy.connectionIncompatible(bundle: bundle, locale: locale), update, .attention)
        case .running(let snapshot):
            if snapshot.isStopping {
                return (Copy.connectionStopping(bundle: bundle, locale: locale), Copy.connectionStoppingWait(count: snapshot.agentsAtWork, bundle: bundle, locale: locale), .attention)
            }
            let detail = Copy.connectionCounts(epics: snapshot.epics.count, busy: snapshot.slots.busy, total: snapshot.slots.total, bundle: bundle, locale: locale)
            let needsYou = snapshot.epics.contains(where: \.needsYou)
            let attention = snapshot.paused || needsYou || snapshot.problem != nil
            let title = snapshot.paused ? Copy.connectionPaused(bundle: bundle, locale: locale) : Copy.connectionRunning(bundle: bundle, locale: locale)
            return (title, detail, attention ? .attention : .running)
        }
    }
}

/// Keeps the state of Carrier current: asks for the snapshot when the engine says something changed and every `safety` seconds, or every `pollInterval` when the engine says nothing or there is no `wake`, tries to connect again
/// every `retryInterval` while not, twice as long after each try that read nothing up to `retryCap`. A notice is read at once unless the last read was less than the poll's wait ago, so an engine at work is read no more often than one that says nothing. `wake` cuts `wait` short. `address` is asked at each attempt, so a changed config file is followed. `run()` blocks, so it belongs on its own thread; `onChange` is called from it, once per
/// poll or attempt. `tick` is called after each snapshot on the same connection (the epic view's requests go there); a monitor that is not to
/// `readsSnapshot` only ticks (`EngineLink`'s second connection, for the epic view, which the engine answers in order with the snapshots of its own). `wait` is how it sleeps: it returns false to end `run()`.
public final class ControlMonitor {
    private let address: () -> ServiceAddress
    private let pollInterval: TimeInterval
    /// When set, how long to wait before the next snapshot, asked each time (the app's `PollPace`); `pollInterval` otherwise.
    private let pollEvery: (() -> TimeInterval)?
    private let retryInterval: TimeInterval
    private let retryCap: () -> TimeInterval
    /// Tries in a row that read nothing.
    private var failures = 0
    private let wait: (TimeInterval) -> Bool
    private let wake: (() -> Void)?
    /// Whether a read was asked for since it was last called, which does not wait for the pace.
    private let hurried: () -> Bool
    private let safety: () -> TimeInterval
    private let onChange: (ConnectionState) -> Void
    private let log: (String) -> Void
    private let tick: (ControlClient) throws -> Void
    private let readsSnapshot: Bool

    public convenience init(
        socketPath: @escaping () -> String,
        pollInterval: TimeInterval = 1,
        retryInterval: TimeInterval = 3,
        wait: @escaping (TimeInterval) -> Bool = { Thread.sleep(forTimeInterval: $0); return true },
        log: @escaping (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) },
        tick: @escaping (ControlClient) throws -> Void = { _ in },
        onChange: @escaping (ConnectionState) -> Void
    ) {
        self.init(address: { .unix(path: socketPath()) }, pollInterval: pollInterval, retryInterval: retryInterval, wait: wait, log: log, tick: tick, onChange: onChange)
    }

    public init(
        address: @escaping () -> ServiceAddress,
        pollInterval: TimeInterval = 1,
        pollEvery: (() -> TimeInterval)? = nil,
        retryInterval: TimeInterval = 3,
        retryCap: @escaping () -> TimeInterval = { 0 },
        wait: @escaping (TimeInterval) -> Bool,
        wake: (() -> Void)? = nil,
        hurried: @escaping () -> Bool = { false },
        safety: @escaping () -> TimeInterval = { PollPace.safetySeconds(looking: PollPace.shared.looking) },
        log: @escaping (String) -> Void,
        readsSnapshot: Bool = true,
        tick: @escaping (ControlClient) throws -> Void = { _ in },
        onChange: @escaping (ConnectionState) -> Void
    ) {
        self.address = address
        self.pollInterval = pollInterval
        self.pollEvery = pollEvery
        self.retryInterval = retryInterval
        self.retryCap = retryCap
        self.wait = wait
        self.wake = wake
        self.hurried = hurried
        self.safety = safety
        self.log = log
        self.readsSnapshot = readsSnapshot
        self.tick = tick
        self.onChange = onChange
    }

    public func run() {
        var carriesOn = true
        repeat {
            failures += 1
            carriesOn = autoreleasepool { connectAndPoll() }
        } while carriesOn && wait(max(retryInterval, min(retryCap(), retryInterval * pow(2, Double(min(failures, 10) - 1)))))
    }

    /// One try: connect, then poll until the connection ends. Its own pool frees what a try that ends at once leaves (the hello of an
    /// incompatible engine, the report that it is stopped); a connection that stays has a pool of its own in each pass of `poll`.
    /// False when `wait` said stop while connected.
    private func connectAndPoll() -> Bool {
        guard let client = ControlClient.connect(address()) else {
            onChange(.stopped)
            return true
        }
        defer { client.close() }
        return poll(client)
    }

    /// Polls until the connection ends; false when `wait` asked to stop.
    private func poll(_ client: ControlClient) -> Bool {
        var hasRead = false
        do {
            let match = protocolMatch(try client.hello().protocolVersion)
            guard match == .match else {
                onChange(.incompatible(update: match.update))
                return true
            }
            let pushes = try wake != nil && client.request("subscribe", requires: .subscribe) != nil
            while true {
                // what was said before this read, it brings
                if pushes { _ = try client.takeNotice() }
                let readAt = Date()
                // This thread lives as long as the app, and its own pool drains when it ends: each pass frees what Foundation autoreleased in it
                // (the JSON writer, its buffer, the strings of the reply), or the app grows about 1 MB a minute while idle.
                try autoreleasepool {
                    if readsSnapshot { onChange(.running(try client.snapshot())) }
                    try tick(client)
                }
                hasRead = true
                failures = 1
                if try rest(client, pushes: pushes, since: readAt) == false { return false }
            }
        } catch let error as SnapshotError {
            log("snapshot does not match this app: \(error)")
            onChange(.incompatible(update: nil))
        } catch {
            if (error as? ControlError) != .closed { log("control connection failed: \(error)") }
            lost(client, hasRead: hasRead)
        }
        return true
    }

    /// A remote connection that worked and broke says nothing: the network does that, and the next try finds out what is wrong.
    private func lost(_ client: ControlClient, hasRead: Bool) {
        guard client.isRemote else { return onChange(.stopped) }
        if client.remoteFailure == .remote(.serverServiceDown) { return onChange(.stopped) }
        if hasRead == false { onChange(.unreachable) }
    }

    /// Waits until the next read is due; false when `wait` asked to stop.
    private func rest(_ client: ControlClient, pushes: Bool, since readAt: Date) throws -> Bool {
        let pace = pollEvery?() ?? pollInterval
        guard pushes, let wake else { return wait(pace) }
        if try client.takeNotice() == false {
            guard let heard = client.onLine(wake) else {
                log("no descriptor to hear the engine on, it is read at the pace")
                return wait(pace)
            }
            defer { heard.cancel() }
            guard wait(safety()) else { return false }
            // woken by something else, or it is time: read now
            if try client.takeNotice() == false || hurried() { return true }
        }
        let left = pace - Date().timeIntervalSince(readAt)
        defer { _ = hurried() }
        return left <= 0 || wait(left)
    }
}
