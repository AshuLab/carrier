import Foundation

/// The commands of the control socket that change something; the allowlist of what the menu can send.
public enum Command: String {
    case pause, resume, checkNow, stop, stopWhenFinished, keepRunning
}

/// Sends one command on a connection of its own (the monitor's belongs to its thread) and waits for the reply.
/// Blocking: call it off the main thread. `stop` is answered with ok first and the connection closes after.
public func send(_ command: Command, socketPath: String) throws {
    guard let client = ControlClient.connect(path: socketPath) else { throw ControlError.closed }
    defer { client.close() }
    // a stop reaches a Carrier left running from before an upgrade, whatever protocol it speaks; the rest only a Carrier of this app's
    if command == .stop { _ = try client.hello() } else { _ = try client.supportedHello() }
    _ = try client.request(command.rawValue)
}

extension PanelSnapshot {
    /// The epics a stop would interrupt: the ones with an agent working. Those that need a person are idle.
    public var runningEpics: Int { epics.filter { $0.status == .running }.count }

    /// What a stop would cut, nil when there is nothing to ask about: the live agents and their epics. With `sessions` unknown the
    /// running epics still ask, and both numbers are 0: the question has none.
    public var stopInterrupts: (agents: Int, epics: Int)? {
        guard let sessions else { return runningEpics > 0 ? (0, 0) : nil }
        return sessions.isEmpty ? nil : (sessions.count, Set(sessions.map { "\($0.repo)#\($0.issue)" }).count)
    }

    /// Stopping asks first when it would interrupt agents; with none running it goes straight through.
    public var stopNeedsConfirmation: Bool { stopInterrupts != nil }

    /// The agents a stop waits for, or cuts: the live runs, else one for each running epic.
    public var agentsAtWork: Int { sessions?.count ?? runningEpics }
}

/// What the person answers when Stop asks.
public enum StopAnswer: Equatable, Sendable {
    case whenFinished, now, cancel

    /// The answer of the alert's button at `index`, in the order of `stopCarrierAlert`.
    public init(button index: Int, canWait: Bool) {
        let answers: [StopAnswer] = canWait ? [.whenFinished, .now, .cancel] : [.now, .cancel]
        self = answers.indices.contains(index) ? answers[index] : .cancel
    }
}

/// Opening the Review tab asks the engine to check GitHub now, but not more than once in `every` seconds per app run.
public struct CheckThrottle {
    private let every: TimeInterval
    private let now: () -> Date
    private var last: Date?

    public init(every: TimeInterval = 30, now: @escaping () -> Date = Date.init) {
        self.every = every
        self.now = now
    }

    /// True when a check may go out now; that moment starts the next wait.
    public mutating func take() -> Bool {
        let moment = now()
        if let last, moment.timeIntervalSince(last) < every { return false }
        last = moment
        return true
    }
}

/// A Check now the person pressed: when, and the snapshot's `nextCheckAt` at that moment.
public struct CheckAsked: Equatable {
    public var at: Date
    public var nextCheckAt: Int?

    public init(at: Date, nextCheckAt: Int?) {
        self.at = at
        self.nextCheckAt = nextCheckAt
    }
}

/// Whether a check is going on, for the button to say so. The engine answers Check now at once and polls on its own, and only
/// schedules the next check when the poll ends: so, after pressing, `nextCheckAt` moving is the end. A check that is due (as the
/// engine's own dashboard reads it) counts too. Shown for at least `minimum` seconds, so a fast one is still seen, and never past
/// `limit`, in case the end never shows.
public func isChecking(_ snapshot: PanelSnapshot, asked: CheckAsked?, now: Date, minimum: TimeInterval = 1, limit: TimeInterval = 30) -> Bool {
    if let next = snapshot.nextCheckAt, next <= snapshot.now { return true }
    guard let asked else { return false }
    let elapsed = now.timeIntervalSince(asked.at)
    return elapsed < minimum || (snapshot.nextCheckAt == asked.nextCheckAt && elapsed < limit)
}
