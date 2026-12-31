import Foundation

/// An epic of one host: two hosts may know the same issue.
public struct EpicRef: Hashable, Sendable {
    /// `ServerChoice.id`.
    public var host: String
    public var repo: String
    public var issue: Int

    public init(host: String = ServerChoice.thisMacID, repo: String, issue: Int) {
        self.host = host
        self.repo = repo
        self.issue = issue
    }
}

/// What one running session said so far. The cursor only moves forward and an event is kept once, in id order, so a repeated
/// or late reply changes nothing. The items are built as the events arrive: events past the newest one are appended and only
/// they are processed; one older than the newest (rare) rebuilds the items.
public struct Transcript: Equatable {
    public private(set) var events: [ExecEvent] = []
    /// What the view draws of the main session (events with no agent id), kept in step with `events`.
    public var items: [TranscriptItem] { builder.items }
    /// How many events the items have processed so far: an append adds its own count, a rebuild adds them all.
    public var work: Int { lanes.reduce(builder.work) { $0 + $1.builder.work } }
    /// One per subagent that has events, in order of appearance (Lanes.swift).
    var lanes: [LaneState] = []
    private var laneIndex: [String: Int] = [:]
    /// The `after` of the next request.
    public private(set) var next = 0
    public private(set) var running = true
    public private(set) var structured = true
    /// The summarised output lines, read only while the harness has no parser yet (`structured` false).
    public internal(set) var tail: [String] = []
    /// The last read failed; it is asked again.
    public internal(set) var unreadable = false
    private var seen = Set<Int>()
    private var builder = TranscriptBuilder()

    public init() {}

    public mutating func apply(_ reply: EventsReply) {
        // runs on the epic view's thread (`EngineLink`), next to a rebuild on another
        let signpost = Signposts.feed.beginInterval("transcript apply", id: Signposts.feed.makeSignpostID())
        defer { Signposts.feed.endInterval("transcript apply", signpost, "\(reply.events.count) events") }
        let fresh = reply.events.filter { seen.insert($0.id).inserted }.sorted { $0.id < $1.id }
        if let first = fresh.first {
            if let last = events.last, first.id < last.id {
                events = (events + fresh).sorted { $0.id < $1.id }
                builder.reset()
                for index in lanes.indices { lanes[index].reset() }
                for event in events { route(event) }
            } else {
                events += fresh
                for event in fresh { route(event) }
            }
        }
        next = max(next, reply.next)
        running = reply.running
        structured = reply.structured
    }

    private mutating func route(_ event: ExecEvent) {
        guard let agent = event.agentId else { return builder.add(event) }
        if laneIndex[agent] == nil {
            laneIndex[agent] = lanes.count
            lanes.append(LaneState(agentId: agent))
        }
        lanes[laneIndex[agent]!].add(event)
    }
}

/// The latest reply of each request for one epic: the model the views read.
public struct EpicData: Equatable {
    public var sessions: SessionsReply?
    public var epic: EpicReply?
    /// By execution id.
    public var transcripts: [String: Transcript] = [:]
}

/// What is on screen. The poller asks for nothing else.
public struct EpicFocus: Equatable {
    public var epic: EpicRef
    public var epicRunning: Bool
    /// The session whose transcript is visible; nil when none is or it is not running.
    public var transcript: String?
    /// Sessions that are not running whose events are wanted once, for their counts.
    public var counting: [String]

    public init(epic: EpicRef, epicRunning: Bool, transcript: String? = nil, counting: [String] = []) {
        self.epic = epic
        self.epicRunning = epicRunning
        self.transcript = transcript
        self.counting = counting
    }
}

/// Asks the engine for the data behind what is on screen, at the cadence of the PRD: `epic` every 3 s, `sessions` every 5 s
/// (both at once when the epic opens), `events` every 1 s while a running session's transcript is visible. The events of the sessions to count are read once each, newest session first,
/// a page per request and up to `pagesPerPoll` requests per poll, after the rest. Nothing with no focus (window closed) and nothing the engine did not advertise.
/// Opening an epic, or coming back to the window with one open, first asks the engine to read it from GitHub (`refreshEpic`).
/// Call `poll` from the connection's thread; `show` may be called from any other, it takes effect at the next `poll`; `now` is the clock.
public final class EpicPoller {
    private enum Kind: CaseIterable {
        case epic, sessions, events

        var interval: TimeInterval {
            switch self {
            case .epic: return 3
            case .sessions: return 5
            case .events: return 1
            }
        }
    }

    /// How long a session whose read failed waits to be asked again.
    private static let retryAfter: TimeInterval = 10

    /// A person who comes back may come from GitHub, so what it says is read again. It is told by who looks (`PollPace.arrivals`), never by the time
    /// between two polls, which a window in the background makes long too.
    private let arrivals: () -> Int
    /// The arrival at which the open epic was last asked to GitHub; nil until it is.
    private var refreshedAt: Int?

    /// How many pages of events one poll may read for the sessions to count: the socket is local and a page takes milliseconds, so
    /// the counts of an epic with many sessions arrive in a poll or two instead of one session per second.
    static let pagesPerPoll = 8
    /// A page with this many events may be followed by another.
    private static let fullPage = 200

    public private(set) var data: [EpicRef: EpicData] = [:]
    private var focus: EpicFocus?
    private let lock = NSLock()
    private var requested: [EpicFocus?] = []
    /// The sessions whose events were read to the end.
    private var counted: Set<String> = []
    private var lastAsked: [Kind: Date] = [:]
    /// The sessions whose read failed: asked again later, not marked as read.
    private var countFailed: [String: Date] = [:]
    private let now: () -> Date
    /// Told that something else is to be read, for whoever runs `poll` to run it now (`EngineLink.wakeTick`).
    public var onShow: (() -> Void)?
    private let onUpdate: (EpicRef, EpicData) -> Void
    private let onCapabilities: (Set<Capability>) -> Void
    private var capabilities: Set<Capability> = []

    /// `onUpdate` is called only when a reply changed what is known about that epic; `onCapabilities` when the hello of the connection
    /// being polled lists something other than the last one did.
    public init(
        now: @escaping () -> Date = Date.init, arrivals: @escaping () -> Int = { PollPace.shared.arrivals }, onCapabilities: @escaping (Set<Capability>) -> Void = { _ in },
        onUpdate: @escaping (EpicRef, EpicData) -> Void
    ) {
        self.now = now
        self.arrivals = arrivals
        self.onCapabilities = onCapabilities
        self.onUpdate = onUpdate
    }

    /// Sets what is on screen: nil when the window is closed. What stops being shown is asked at once when it is shown again.
    /// Whether an epic was asked for (opened, or closed) and not read yet: that is read at the next tick even if nobody can see the window yet,
    /// which an opening window is not for the first moments.
    public var hasPendingFocus: Bool {
        lock.lock()
        defer { lock.unlock() }
        return requested.isEmpty == false
    }

    public func show(_ next: EpicFocus?) {
        lock.lock()
        requested.append(next)
        lock.unlock()
        onShow?()
    }

    private func apply(_ next: EpicFocus?) {
        guard next != focus else { return }
        if next?.epic != focus?.epic { (lastAsked, refreshedAt) = ([:], nil) }
        if next?.transcript != focus?.transcript { lastAsked[.events] = nil }
        focus = next
    }

    /// Sends what is due. A request the engine refuses is dropped until the next hello; a dead connection is thrown.
    public func poll(_ client: ControlClient) throws {
        let signpost = Signposts.poll.beginInterval("epic poll", id: Signposts.poll.makeSignpostID())
        var asked = 0
        defer { Signposts.poll.endInterval("epic poll", signpost, "\(asked) resources") }
        lock.lock()
        let pending = requested
        requested = []
        lock.unlock()
        pending.forEach(apply)
        if client.capabilities != capabilities {
            capabilities = client.capabilities
            onCapabilities(capabilities)
        }
        let moment = now()
        guard let focus else { return }
        let key = focus.epic
        let arrival = arrivals()
        if refreshedAt != arrival {
            refreshedAt = arrival
            do { try client.refreshEpic(repo: key.repo, issue: key.issue) } catch ControlError.remote, ControlError.badLine, ControlError.timeout {}
        }
        // an engine that says when something changed is polled only then: everything on screen may have
        let pushes = capabilities.contains(.subscribe)
        for kind in Kind.allCases where isDue(kind, focus, moment, pushes: pushes) {
            lastAsked[kind] = moment
            asked += 1
            do {
                switch kind {
                case .epic: if let reply = try client.epic(repo: key.repo, issue: key.issue) { update(key) { $0.epic = reply } }
                case .sessions: if let reply = try client.sessions(repo: key.repo, issue: key.issue) { update(key) { $0.sessions = reply } }
                case .events:
                    let id = focus.transcript ?? ""
                    let after = data[key]?.transcripts[id]?.next ?? 0
                    do {
                        if let reply = try client.events(executionId: id, after: after) {
                            took(reply, of: id, key)
                            if reply.events.count >= Self.fullPage { client.readAgainSoon() }
                            if reply.structured == false { try tail(id, key, client) }
                        }
                    } catch ControlError.remote, ControlError.badLine, ControlError.timeout {
                        mark(id, key, unreadable: true)
                    }
                }
            } catch ControlError.remote, ControlError.badLine, ControlError.timeout {
                continue
            }
        }
        for _ in 0..<Self.pagesPerPoll {
            guard try count(focus, client, moment) else { return }
        }
        client.readAgainSoon()
    }

    /// One page of the events of the first session still to count; false when there is none left.
    private func count(_ focus: EpicFocus, _ client: ControlClient, _ moment: Date) throws -> Bool {
        func waiting(_ id: String) -> Bool { countFailed[id].map { moment.timeIntervalSince($0) < Self.retryAfter } ?? false }
        guard let id = focus.counting.first(where: { counted.contains($0) == false && $0 != focus.transcript && waiting($0) == false }) else { return false }
        let key = focus.epic
        do {
            let after = data[key]?.transcripts[id]?.next ?? 0
            guard let reply = try client.events(executionId: id, after: after) else { return false }
            took(reply, of: id, key)
            if reply.structured == false, try tail(id, key, client) == false {
                countFailed[id] = moment
                return true
            }
            if reply.running == false && reply.events.count < Self.fullPage { counted.insert(id) }
        } catch ControlError.remote, ControlError.badLine, ControlError.timeout {
            countFailed[id] = moment
            mark(id, key, unreadable: true)
        }
        return true
    }

    /// The latest summarised lines of a session whose harness has no events; false when they could not be read.
    @discardableResult private func tail(_ id: String, _ key: EpicRef, _ client: ControlClient) throws -> Bool {
        do {
            let lines = try client.tail(executionId: id, lines: 60)
            update(key) { $0.transcripts[id, default: Transcript()].tail = lines }
            mark(id, key, unreadable: false)
            return true
        } catch ControlError.remote, ControlError.badLine, ControlError.timeout {
            mark(id, key, unreadable: true)
            return false
        }
    }

    private func took(_ reply: EventsReply, of id: String, _ key: EpicRef) {
        update(key) {
            $0.transcripts[id, default: Transcript()].apply(reply)
            // with no events of its own it is readable only once its lines are
            if reply.structured { $0.transcripts[id]?.unreadable = false }
        }
    }

    private func mark(_ id: String, _ key: EpicRef, unreadable: Bool) {
        update(key) { $0.transcripts[id, default: Transcript()].unreadable = unreadable }
    }

    private func isDue(_ kind: Kind, _ focus: EpicFocus, _ moment: Date, pushes: Bool) -> Bool {
        switch kind {
        case .epic, .sessions: break
        case .events:
            guard let id = focus.transcript else { return false }
            if data[focus.epic]?.transcripts[id]?.running == false { return false }
        }
        guard pushes == false, let last = lastAsked[kind] else { return true }
        return moment.timeIntervalSince(last) >= kind.interval
    }

    private func update(_ key: EpicRef, _ change: (inout EpicData) -> Void) {
        var current = data[key] ?? EpicData()
        let before = current
        change(&current)
        guard current != before || data[key] == nil else { return }
        data[key] = current
        onUpdate(key, current)
    }
}
