import Foundation
import Synchronization

/// How the app waits to ask the sessions service and the engine again. The sessions service pushes change notices, so a host that answers is read when it says something changed and, as a safety net for a
/// notice that never came, every `safetySeconds`. While a host is not pushing on the connection (it is new, it dropped or it did not answer) the wait is the pace below: while the person is looking (the app is active and its window is
/// on screen) every 2 seconds, so a reconnect shows within a moment; otherwise every 5 seconds, and every 10 in Low Power Mode. An engine from before the notices is read at this pace. This pace keeps no session awake: the chat
/// host closes an idle session that no request about it names for ten minutes, and listing the sessions names none (a conversation's own `events` and its subscription do).
/// It has no state of its own to decide: `Viewing` writes it, for the threads that cannot read an object of the main actor.
public final class PollPace: Sendable {
    public static let shared = PollPace()
    public static let attentiveSeconds: TimeInterval = 2
    public static let backgroundSeconds: TimeInterval = 5
    public static let lowPowerSeconds: TimeInterval = 10
    /// The longest a host goes unread while someone can see the window, and while nobody can: a notice is at most once and may be lost, so this is how late a change
    /// can show, and how late This Mac's service gone silent is told as not answering (the read then waits at most 5 seconds more). A remote host's silent socket is ended sooner, by `WebSocketTransport`'s heartbeat.
    public static let safetyLookingSeconds: TimeInterval = 20
    public static let safetyAwaySeconds: TimeInterval = 60

    private struct Mirror {
        var state = ViewingState.hidden
        var lowPower = false
        var arrivals = 0
    }

    private let mirror = Mutex(Mirror())

    public init() {}

    /// Called by `Viewing` when something it tells changed.
    public func set(_ state: ViewingState, lowPower: Bool) {
        mirror.withLock {
            if state == .focused, $0.state != .focused { $0.arrivals += 1 }
            ($0.state, $0.lowPower) = (state, lowPower)
        }
    }

    /// How many times the person came to the window: what is read only when they come back compares it with the last one it saw.
    public var arrivals: Int { mirror.withLock { $0.arrivals } }

    /// The wait before the next ask.
    public var seconds: TimeInterval {
        let now = mirror.withLock { $0 }
        if now.state == .focused { return Self.attentiveSeconds }
        return now.lowPower ? Self.lowPowerSeconds : Self.backgroundSeconds
    }

    /// The wait of what only serves the window (its sessions list, the epic it shows): `seconds` while someone can see it, and the pause of a
    /// conversation while not, which a change of who looks cuts short. Never above a minute, as the host hears from the app to keep sessions awake.
    public var windowSeconds: TimeInterval { looking ? seconds : conversationPause }

    /// The wait between two safety reads of a host that pushes notices.
    public static func safetySeconds(looking: Bool) -> TimeInterval { looking ? safetyLookingSeconds : safetyAwaySeconds }

    /// Someone can see the window.
    public var looking: Bool {
        mirror.withLock { $0.state.canBeSeen }
    }
}

/// The wait between two reads of the sessions service, which can be cut short: after the person archives a session, the list is read at once and
/// not at the next tick. A `wake` that comes before the wait starts (while a read is in flight) makes the next wait return at once.
public final class PollNap: Sendable {
    private struct State {
        var sleeping: Task<Void, Never>?
        var woken = false
        var wakes = 0
    }

    private let state = Mutex(State())

    public init() {}

    /// How many times it was woken, for the tests of who wakes it.
    var wakes: Int { state.withLock { $0.wakes } }

    public func wake() {
        state.withLock {
            $0.wakes += 1
            $0.woken = true
            $0.sleeping?.cancel()
        }
    }

    public func sleep(seconds: TimeInterval) async {
        let nap = Task<Void, Never> { _ = try? await Task.sleep(for: .seconds(seconds)) }
        let skip = state.withLock { state in
            if state.woken { return true }
            state.sleeping = nap
            return false
        }
        if skip { nap.cancel() } else { await nap.value }
        state.withLock {
            $0.sleeping = nil
            $0.woken = false
        }
    }
}

/// What ends a thread that works for the app: the thread sleeps in `wait`, which `set` cuts short at once and ends for good, and `wake` cuts short
/// once (a `wake` that comes while the thread works makes its next wait return at once, as `PollNap` does).
/// The thread sleeps for real in between: it used to wake ten times a second to look at the flag.
public final class StopFlag: @unchecked Sendable {
    private let condition = NSCondition()
    private var stopped = false
    private var woken = false
    private var hurried = false

    public init() {}

    public var isSet: Bool {
        condition.lock()
        defer { condition.unlock() }
        return stopped
    }

    public func set() {
        condition.lock()
        stopped = true
        condition.broadcast()
        condition.unlock()
    }

    /// The next `wait` returns at once, or the one under way does.
    public func wake() {
        condition.lock()
        woken = true
        condition.broadcast()
        condition.unlock()
    }

    /// The same, by who wants a read now: `takeHurry` says so once, also when a `wake` came with it.
    public func hurry() {
        condition.lock()
        hurried = true
        condition.unlock()
        wake()
    }

    public func takeHurry() -> Bool {
        condition.lock()
        defer { condition.unlock() }
        defer { hurried = false }
        return hurried
    }

    /// Sleeps `seconds`, or less when `set` or `wake` is called meanwhile; false once it is set, which ends the caller's loop.
    public func wait(_ seconds: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        condition.lock()
        defer { condition.unlock() }
        // a wake-up with neither flag up (spurious) waits again until the deadline
        while stopped == false, woken == false, condition.wait(until: deadline) {}
        woken = false
        return stopped == false
    }
}
