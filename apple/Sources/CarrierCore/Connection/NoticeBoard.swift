import Foundation
import Synchronization

/// Who hears what one connection's service announces (`HostNotice`): the loop that reads the sessions, which a notice wakes, and each conversation that follows a session, which is
/// told the session's latest cursor. It is read by the connection's own thread, in the order the notices came, so everything here is synchronous and never waits.
final class NoticeBoard: Sendable {
    private struct State {
        var followers: [String: [Int: AsyncStream<Int>.Continuation]] = [:]
        var tokens = 0
        /// Who is told, for each session, that something under its folder changed.
        var fileWatchers: [String: [Int: AsyncStream<Void>.Continuation]] = [:]
        /// Who is told the revision of the host's offers each time a notice says it changed.
        var offerWatchers: [Int: AsyncStream<String>.Continuation] = [:]
        /// Who is told the revision of the host's projects each time a notice says it changed, and when a new connection is subscribed to them.
        var projectWatchers: [Int: AsyncStream<String>.Continuation] = [:]
        /// How many `projects` notices came: the answer to a `subscribe` is older than any notice that came after it was sent.
        var projectNotices = 0
        /// Who is told the revision of the host's `engine.json` each time a notice says it changed, and when a new connection is subscribed to it.
        var engineConfigWatchers: [Int: AsyncStream<String>.Continuation] = [:]
        /// How many `engineConfig` notices came: the answer to a `subscribe` is older than any notice that came after it was sent.
        var engineConfigNotices = 0
        /// The sessions loop sleeps in the long wait of a host that pushes notices: only then does the end of the connection cut it short (a read that fails by itself backs off).
        var idleLive = false
    }

    private let state = Mutex(State())
    private let nap: PollNap

    init(nap: PollNap) { self.nap = nap }

    /// A notice came: the sessions loop reads again (a wake that comes during a read makes exactly one more read after it), and a conversation hears of its session's new cursor.
    func route(_ notice: HostNotice) {
        switch notice {
        case .sessions:
            nap.wake()
        case .session(let id, let cursor):
            for follower in state.withLock({ state in state.followers[id].map { Array($0.values) } ?? [] }) { follower.yield(cursor) }
        case .offers(let rev):
            for watcher in state.withLock({ Array($0.offerWatchers.values) }) { watcher.yield(rev) }
        case .projects(let rev):
            state.withLock { $0.projectNotices += 1 }
            deliver(projects: rev)
        case .engineConfig(let rev):
            state.withLock { $0.engineConfigNotices += 1 }
            deliver(engineConfig: rev)
        case .files(let id):
            deliver(files: [id])
        }
    }

    /// The service closed the connection: the loop that waits for notices reads at once, so a host that went away is told and backed off from now and not at the end of the safety wait.
    func connectionEnded() {
        if state.withLock({ $0.idleLive }) { nap.wake() }
        // who follows the engine config has nothing pushed to it now: its stream ends, as the notice streams say ("ends when the host stops pushing"), and it asks again at a pace until the host is back and subscribed again (`ServerSettingsFollower`)
        for watcher in state.withLock({ Array($0.engineConfigWatchers.values) }) { watcher.finish() }
    }

    func setIdleLive(_ idle: Bool) { state.withLock { $0.idleLive = idle } }

    /// Registers `continuation` for `id`; nil, and nothing registered, for a session beyond the 50 a connection can subscribe to.
    func add(_ id: String, _ continuation: AsyncStream<Int>.Continuation) -> Int? {
        state.withLock { state in
            guard state.followers[id] != nil || state.followers.count < maxSubscribedSessions else { return nil }
            state.tokens += 1
            state.followers[id, default: [:]][state.tokens] = continuation
            return state.tokens
        }
    }

    func remove(_ id: String, _ token: Int) {
        state.withLock { state in
            state.followers[id]?[token] = nil
            if state.followers[id]?.isEmpty == true { state.followers[id] = nil }
        }
    }

    /// Registers `continuation` to be told that something under the folder of `id` changed; nil, and nothing registered, for a session beyond the 50 a connection can subscribe to.
    func addFiles(_ id: String, _ continuation: AsyncStream<Void>.Continuation) -> Int? {
        state.withLock { state in
            guard state.fileWatchers[id] != nil || state.fileWatchers.count < maxSubscribedSessions else { return nil }
            state.tokens += 1
            state.fileWatchers[id, default: [:]][state.tokens] = continuation
            return state.tokens
        }
    }

    func removeFiles(_ id: String, _ token: Int) {
        state.withLock { state in
            state.fileWatchers[id]?[token] = nil
            if state.fileWatchers[id]?.isEmpty == true { state.fileWatchers[id] = nil }
        }
    }

    /// The sessions whose files someone wants, in a fixed order.
    var fileIds: [String] { state.withLock { $0.fileWatchers.keys.sorted() } }

    /// Tells those who watch the files of each session that something changed: a notice, or a new subscription, which closes the gap since their last read.
    func deliver(files ids: [String]) {
        for id in ids {
            for watcher in state.withLock({ state in state.fileWatchers[id].map { Array($0.values) } ?? [] }) { watcher.yield() }
        }
    }

    /// Registers `continuation` to be told the revision of the host's offers; the token takes it off again.
    func watchOffers(_ continuation: AsyncStream<String>.Continuation) -> Int {
        state.withLock { state in
            state.tokens += 1
            state.offerWatchers[state.tokens] = continuation
            return state.tokens
        }
    }

    func unwatchOffers(_ token: Int) { state.withLock { $0.offerWatchers[token] = nil } }

    /// Registers `continuation` to be told the revision of the host's projects; the token takes it off again.
    func watchProjects(_ continuation: AsyncStream<String>.Continuation) -> Int {
        state.withLock { state in
            state.tokens += 1
            state.projectWatchers[state.tokens] = continuation
            return state.tokens
        }
    }

    func unwatchProjects(_ token: Int) { state.withLock { $0.projectWatchers[token] = nil } }

    /// How many `projects` notices this board was told.
    var projectNotices: Int { state.withLock { $0.projectNotices } }

    /// Whether anyone wants the host's projects pushed.
    var watchesProjects: Bool { state.withLock { $0.projectWatchers.isEmpty == false } }

    /// The revision the host's projects have, from a notice or from the answer to the subscribe that turned them on: the watchers read when it is not the one they hold.
    func deliver(projects rev: String) {
        for watcher in state.withLock({ Array($0.projectWatchers.values) }) { watcher.yield(rev) }
    }

    /// Registers `continuation` to be told the revision of the host's `engine.json`; the token takes it off again.
    func watchEngineConfig(_ continuation: AsyncStream<String>.Continuation) -> Int {
        state.withLock { state in
            state.tokens += 1
            state.engineConfigWatchers[state.tokens] = continuation
            return state.tokens
        }
    }

    func unwatchEngineConfig(_ token: Int) { state.withLock { $0.engineConfigWatchers[token] = nil } }

    /// How many `engineConfig` notices this board was told.
    var engineConfigNotices: Int { state.withLock { $0.engineConfigNotices } }

    /// Whether anyone wants the host's engine config pushed.
    var watchesEngineConfig: Bool { state.withLock { $0.engineConfigWatchers.isEmpty == false } }

    /// The revision the host's engine config has, from a notice or from the answer to the subscribe that turned it on: the watchers read when it is not the one they hold.
    func deliver(engineConfig rev: String) {
        for watcher in state.withLock({ Array($0.engineConfigWatchers.values) }) { watcher.yield(rev) }
    }

    /// Whether anyone wants the host's offers pushed.
    var watchesOffers: Bool { state.withLock { $0.offerWatchers.isEmpty == false } }

    /// The ids followed now, in a fixed order.
    var ids: [String] { state.withLock { $0.followers.keys.sorted() } }

    /// What the host said each followed session's cursor is: heard by its followers like a notice, which closes the gap between their last read and the subscription.
    func deliver(_ cursors: [String: Int]) {
        for (id, cursor) in cursors { route(.session(id: id, cursor: cursor)) }
    }
}

/// Runs one piece of work at a time, in the order it was asked: a connection takes requests in the order they are sent, and `subscribe` replaces the whole set, so two of them
/// must not overlap.
actor Serial {
    private var busy = false
    private(set) var waiting: [CheckedContinuation<Void, Never>] = []

    func run<Value: Sendable>(_ work: @Sendable () async throws -> Value) async rethrows -> Value {
        if busy { await withCheckedContinuation { waiting.append($0) } }
        busy = true
        defer {
            if waiting.isEmpty { busy = false } else { waiting.removeFirst().resume() }
        }
        return try await work()
    }
}
