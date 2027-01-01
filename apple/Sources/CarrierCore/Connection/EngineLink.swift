import Foundation
import Synchronization

// The app's reads of the engine (docs/macos/app-shell.md#how-the-app-reads-the-engine): one connection for the state, however many ask for it,
// and the window's epic requests on a second one while it is open.

/// The app's one reader of one engine: This Mac's (`shared`) over its control socket, or a remote host's over its WebSocket (`HostConnection.engine`).
/// The menu and the window both want the engine's state: `states()` gives it to each, and one `ControlMonitor` reads it for them all, so the engine builds
/// and serializes one `snapshot` a read and not one per listener. The first listener starts the reads and the last one stops them; one that comes later is
/// given the last state at once, and `refresh` reads again now and not at the end of the wait (the window shows the last state, then the read it asked for).
/// An engine that says when something changed is read then and on a slow safety read; the wait for one that does not is the app's `PollPace`, which follows who is looking. A connection of This Mac that breaks is told as `.stopped`, and a remote one as `.unreachable` unless its host says that no engine runs there (again on each try while the engine is away: every `retry` seconds, and less and less often a remote one, up to `retryCaps`).
///
/// The engine answers each connection in order, and a `files` or an `epic` waits on git for as long as seconds, so the epic view's requests do not share the
/// connection of the snapshots: they would hold the menu's state back (and past the client's timeout, which reads as the engine being stopped).
/// `setTick` gives them one connection of their own, opened while the window has a tick set and closed when it is taken away; the actions (pause, resume,
/// check now, reload) keep theirs, one per request.
public final class EngineLink: @unchecked Sendable {
    public static let shared = EngineLink(path: { controlSocketPath() })

    private struct State {
        var listeners: [Int: AsyncStream<ConnectionState>.Continuation] = [:]
        var nextListener = 0
        var latest: ConnectionState?
        /// Set while the state is being read: the flag of the monitor's thread, which ends it.
        var reading: StopFlag?
        var tick: ((ControlClient) throws -> Void)?
        var watched = true
        /// Set while the epic view's connection is open.
        var epic: StopFlag?
    }

    private let address: () -> ServiceAddress
    private let safety: () -> TimeInterval
    private let pace: () -> TimeInterval
    private let retry: TimeInterval
    private let log: (String) -> Void
    private let state = Mutex(State())
    /// Held for as long as the epic view's connection lives, so a tick put back after one taken away starts when that one is done: the epic poller is for one thread at a time.
    private let epicThread = NSLock()
    /// Test seam: runs in `states()` right before the newcomer is told the last state, where that is done.
    var beforeReplay: (() -> Void)?

    public convenience init(
        path: @escaping () -> String, pace: @escaping () -> TimeInterval = { PollPace.shared.seconds }, retry: TimeInterval = 3,
        log: @escaping (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) }
    ) {
        self.init(address: { .unix(path: path()) }, pace: pace, retry: retry, log: log)
    }

    /// `safety` is the wait between two reads of an engine that says when something changed.
    public init(
        address: @escaping () -> ServiceAddress, pace: @escaping () -> TimeInterval = { PollPace.shared.seconds }, retry: TimeInterval = 3,
        safety: @escaping () -> TimeInterval = { PollPace.safetySeconds(looking: PollPace.shared.looking) },
        log: @escaping (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) }
    ) {
        self.address = address
        self.safety = safety
        self.pace = pace
        self.retry = retry
        self.log = log
    }

    /// The state of the engine as of the last read, then each read after it, until what iterates it ends. A listener that does not keep up is given only the newest.
    public func states() -> AsyncStream<ConnectionState> {
        let (stream, continuation) = AsyncStream.makeStream(of: ConnectionState.self, bufferingPolicy: .bufferingNewest(1))
        let (id, start) = state.withLock { state -> (Int, StopFlag?) in
            let id = state.nextListener
            state.nextListener += 1
            state.listeners[id] = continuation
            // told under the lock: a read published between the registering and this would be overwritten by the older state (`yield` does not wait)
            if let latest = state.latest {
                beforeReplay?()
                continuation.yield(latest)
            }
            guard state.reading == nil else { return (id, nil) }
            let flag = StopFlag()
            state.reading = flag
            return (id, flag)
        }
        continuation.onTermination = { [weak self] _ in self?.stopListening(id) }
        if let start { Thread.detachNewThread { self.read(until: start) } }
        return stream
    }

    /// Reads the state and the open epic now and not at the end of the wait.
    public func refresh() {
        let flags = state.withLock { [$0.reading, $0.epic] }
        flags.forEach { $0?.hurry() }
    }

    /// Runs the tick now: what is on screen is another epic.
    public func wakeTick() { state.withLock { $0.epic }?.hurry() }

    /// Whether what shows the engine is on screen: while it is not, an engine that says nothing is read every `unwatchedSeconds`, and one that does no more often than that.
    public func watch(_ watched: Bool) {
        let changed = state.withLock { state in
            defer { state.watched = watched }
            return state.watched != watched
        }
        if changed, watched { refresh() }
    }

    static let unwatchedSeconds: TimeInterval = 20
    /// The longest between two tries of a remote engine that does not answer or is not running, while it is on screen and while it is not.
    static let retryCaps: (watched: TimeInterval, unwatched: TimeInterval) = (12, 60)

    /// This Mac's engine is a socket away: it is tried at the same pace always.
    private func retryCap() -> TimeInterval {
        guard address().isLocal == false else { return retry }
        return state.withLock { $0.watched } ? Self.retryCaps.watched : Self.retryCaps.unwatched
    }

    private func wait() -> TimeInterval { state.withLock { $0.watched } ? pace() : max(pace(), Self.unwatchedSeconds) }

    /// Ends the connections and opens others for whoever listens: the address changed, or the socket may have died unseen.
    public func reconnect() {
        let (old, reading, epic) = state.withLock { state -> ([StopFlag?], StopFlag?, StopFlag?) in
            let old = [state.reading, state.epic]
            state.reading = state.reading == nil ? nil : StopFlag()
            state.epic = state.epic == nil ? nil : StopFlag()
            return (old, state.reading, state.epic)
        }
        old.forEach { $0?.set() }
        if let reading { Thread.detachNewThread { self.read(until: reading) } }
        if let epic { Thread.detachNewThread { self.readEpic(until: epic) } }
    }

    /// The host is gone: everyone who listens is told it ended, and the connections close.
    public func finish() {
        setTick(nil)
        let listeners = state.withLock { Array($0.listeners.values) }
        listeners.forEach { $0.finish() }
    }

    /// Sets what the window asks of the engine at each pass (its epic's requests), or takes it away with nil when it closes. Set, it runs on a
    /// connection of its own at the same pace, and not at all while nil.
    public func setTick(_ tick: ((ControlClient) throws -> Void)?) {
        let start = state.withLock { state -> StopFlag? in
            state.tick = tick
            if tick == nil {
                state.epic?.set()
                state.epic = nil
                return nil
            }
            guard state.epic == nil else { return nil }
            let flag = StopFlag()
            state.epic = flag
            return flag
        }
        if let start { Thread.detachNewThread { self.readEpic(until: start) } }
    }

    private func stopListening(_ id: Int) {
        let stopped = state.withLock { state -> StopFlag? in
            state.listeners[id] = nil
            guard state.listeners.isEmpty else { return nil }
            // no one is told what was before when someone listens again: the last state would be as old as the pause
            state.latest = nil
            defer { state.reading = nil }
            return state.reading
        }
        stopped?.set()
    }

    private func read(until stop: StopFlag) {
        ControlMonitor(
            address: address, pollEvery: { [self] in wait() }, retryInterval: retry, retryCap: { [self] in retryCap() }, wait: stop.wait, wake: stop.wake, hurried: stop.takeHurry, safety: safety, log: log,
            onChange: { [self] in publish($0, from: stop) }
        ).run()
    }

    private func readEpic(until stop: StopFlag) {
        epicThread.lock()
        defer { epicThread.unlock() }
        guard stop.isSet == false else { return }
        // what this connection reports of the engine is the other one's to tell
        ControlMonitor(
            address: address, pollEvery: pace, retryInterval: retry, retryCap: { [self] in retryCap() }, wait: stop.wait, wake: stop.wake, hurried: stop.takeHurry, safety: safety, log: { [log] in log("epic connection: \($0)") }, readsSnapshot: false,
            tick: { [self] client in try state.withLock { $0.tick }?(client) }, onChange: { _ in }
        ).run()
    }

    /// Told to everyone who listens; a read that was the last of a monitor already let go is not.
    private func publish(_ new: ConnectionState, from stop: StopFlag) {
        let heard = state.withLock { state -> [AsyncStream<ConnectionState>.Continuation] in
            guard state.reading === stop else { return [] }
            state.latest = new
            return Array(state.listeners.values)
        }
        for listener in heard { listener.yield(new) }
    }
}
