import Foundation
import Testing
@testable import CarrierCore

private let snapshotURL = testPaths().fixtures.appendingPathComponent("snapshot.json")

private func snapshotJSON(now: Int) throws -> String {
    var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: snapshotURL)) as? [String: Any])
    json["now"] = now
    return String(decoding: try JSONSerialization.data(withJSONObject: json), as: UTF8.self)
}

private func nowOf(_ state: ConnectionState) -> Int? {
    if case .running(let snapshot) = state { return snapshot.now }
    return nil
}

/// An engine that answers `snapshot` with a `now` that counts the answers, and counts what it is asked, by connection and by command.
/// `files` can be held, as the engine holds it while git works.
private final class ScriptEngine: @unchecked Sendable {
    private let lock = NSLock()
    private var connected = 0
    private var asked: [String: Int] = [:]
    private var snapshots = 0
    private var live: [ServerConnection] = []
    private var commandsByConnection: [Int: [String]] = [:]
    private var gate: DispatchSemaphore?
    private var firstSnapshotGate: DispatchSemaphore?
    private(set) var server: TestServer!

    init(path: String? = nil) {
        let hello = "{\"event\":\"hello\",\"protocol\":3,\"pid\":42,\"startedAt\":1000,\"version\":\"0.2.0\",\"capabilities\":[\"epic\",\"files\"]}\n"
        server = TestServer(path: path) { [self] connection in
            let number = locked { () -> Int in
                connected += 1
                live.append(connection)
                return connected
            }
            defer { locked { live.removeAll { $0.fd == connection.fd } } }
            connection.send(hello)
            while let line = connection.readLine() {
                let request = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any]
                guard let id = request?["id"] as? Int, let command = request?["cmd"] as? String else { return }
                let (now, wait) = locked { () -> (Int, DispatchSemaphore?) in
                    asked[command, default: 0] += 1
                    commandsByConnection[number, default: []].append(command)
                    if command == "snapshot" { snapshots += 1 }
                    return (snapshots, command == "files" ? gate : (command == "snapshot" && snapshots == 1 ? firstSnapshotGate : nil))
                }
                wait?.wait()
                if command == "snapshot" {
                    connection.send("{\"id\":\(id),\"ok\":true,\"data\":\((try? snapshotJSON(now: now)) ?? "{}")}\n")
                } else {
                    connection.send("{\"id\":\(id),\"ok\":true,\"data\":null}\n")
                }
            }
        }
    }

    var path: String { server.path }
    var connections: Int { locked { connected } }
    var open: Int { locked { live.count } }
    func asks(_ command: String) -> Int { locked { asked[command, default: 0] } }
    /// The commands each connection (numbered from 1, in the order they were accepted) was sent.
    var commands: [Int: [String]] { locked { commandsByConnection } }
    func hold() { locked { gate = DispatchSemaphore(value: 0) } }
    /// The engine does not answer the first `snapshot` until `release`.
    func holdFirstSnapshot() { locked { firstSnapshotGate = DispatchSemaphore(value: 0) } }
    func release() {
        let held = locked { () -> [DispatchSemaphore?] in
            defer { (gate, firstSnapshotGate) = (nil, nil) }
            return [gate, firstSnapshotGate]
        }
        held.forEach { $0?.signal() }
    }

    /// The engine goes away: what is connected is closed and no one is taken.
    func stop() {
        server.stop()
        locked { live.forEach { _ = Darwin.shutdown($0.fd, SHUT_RDWR) } }
    }

    private func locked<Value>(_ body: () -> Value) -> Value { lock.lock(); defer { lock.unlock() }; return body() }
}

private func until(_ done: @escaping () -> Bool) async -> Bool {
    for _ in 0..<6000 {
        if done() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

/// One listener of the link, which keeps its place in the stream between reads. Letting go of it is leaving.
/// A read that runs out of time ends the stream (a cancelled `next` does), so only a test that expects an answer waits with a bound.
private final class Listener: @unchecked Sendable {
    private var iterator: AsyncStream<ConnectionState>.AsyncIterator

    init(_ stream: AsyncStream<ConnectionState>) { iterator = stream.makeAsyncIterator() }

    /// The next `count` states, or fewer when `seconds` pass first.
    func take(_ count: Int, seconds: Double = 5) async -> [ConnectionState] {
        await withTaskGroup(of: [ConnectionState]?.self) { group in
            group.addTask {
                var got: [ConnectionState] = []
                while got.count < count, let state = await self.iterator.next() { got.append(state) }
                return got
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(seconds))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first ?? []
        }
    }

    /// Whether a `.stopped` comes within `seconds`.
    func untilStopped(seconds: Double = 5) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            guard let state = await take(1, seconds: seconds).first else { return false }
            if state == .stopped { return true }
        }
        return false
    }
}

/// A link that reads at the pace the test gives: an hour by default, so a read is made only when the test asks (`refresh`).
private func link(_ engine: ScriptEngine, pace: TimeInterval = 3600) -> EngineLink {
    EngineLink(path: { engine.path }, pace: { pace }, retry: 0.02, log: { _ in })
}

// One owner for the menu and the window: one connection, one snapshot a read.

/// What a listener was told, kept by a task that iterates it: the highest `now` and the last one.
private final class Seen: @unchecked Sendable {
    private let lock = NSLock()
    private var most = 0, latest = 0
    var value: Int { lock.lock(); defer { lock.unlock() }; return most }
    var last: Int { lock.lock(); defer { lock.unlock() }; return latest }
    private func record(_ now: Int) {
        lock.lock()
        (most, latest) = (max(most, now), now)
        lock.unlock()
    }
    func keep(_ stream: AsyncStream<ConnectionState>) -> Task<Void, Never> {
        Task {
            for await state in stream {
                if let now = nowOf(state) { record(now) }
            }
        }
    }
}

private final class LockedInt: @unchecked Sendable {
    private let lock = NSLock()
    private var number = 0
    var value: Int { lock.lock(); defer { lock.unlock() }; return number }
    func set(_ new: Int) { lock.lock(); number = new; lock.unlock() }
}

// The engine goes and comes back.

@Test func oneListenerLeavingLeavesTheConnectionAndTheLastStateToTheOthers() async {
    let engine = ScriptEngine()
    defer { engine.stop() }
    let link = link(engine)
    let menu = Listener(link.states())
    var window: Listener? = Listener(link.states())
    #expect(await menu.take(1).compactMap(nowOf) == [1])
    #expect(await window?.take(1).compactMap(nowOf) == [1])
    // the window closes and the menu stays: the reads go on for it, on the same connection
    window = nil
    #expect(window == nil)
    // the last state is still told at once to the one who comes next, with no read made for it
    #expect(await Listener(link.states()).take(1, seconds: 1).compactMap(nowOf) == [1])
    link.refresh()
    #expect(await menu.take(1, seconds: 2).compactMap(nowOf) == [2])
    #expect(engine.connections == 1 && engine.open == 1)
}

// The epic view's requests: the window's, on a connection of their own while it is open.

@Test func aFilesRequestHeldByTheEngineDoesNotHoldBackTheSnapshots() async {
    let engine = ScriptEngine()
    defer { engine.stop() }
    engine.hold()
    let link = link(engine)
    let listener = Listener(link.states())
    _ = await listener.take(1)
    link.setTick { client in _ = try client.request("files", requires: .files, fields: ",\"repo\":\"a/b\",\"issue\":1") }
    #expect(await until { engine.asks("files") == 1 })
    // the engine answers a connection in order: the files the tick waits for are not between the menu and its snapshot,
    // and the link's lock is not held across it (a refresh and a snapshot would wait for the 5 s the files request takes to run out)
    let start = ContinuousClock.now
    link.refresh()
    #expect(await listener.take(1, seconds: 2).compactMap(nowOf) == [2])
    link.refresh()
    #expect(await listener.take(1, seconds: 2).compactMap(nowOf) == [3])
    #expect(ContinuousClock.now - start < .seconds(2))
    engine.release()
}

@Test func aTickSetTwiceWithoutBeingTakenAwayReplacesTheFirstAndTakingItAwayEndsThePoll() async {
    let engine = ScriptEngine()
    defer { engine.stop() }
    let link = link(engine, pace: 0.01)
    let listener = Listener(link.states())
    _ = await listener.take(1)
    final class Held: @unchecked Sendable {}
    weak var weakFirst: Held?
    let second = LockedInt()
    do {
        let held = Held()
        weakFirst = held
        link.setTick { _ in _ = held }
    }
    link.setTick { _ in second.set(second.value + 1) }
    #expect(await until { second.value >= 3 })
    #expect(await until { weakFirst == nil })
    // one connection for the poll, and one thread that taking the tick away ends
    #expect(engine.connections == 2)
    link.setTick(nil)
    #expect(await until { engine.open == 1 })
    let after = second.value
    try? await Task.sleep(for: .milliseconds(100))
    #expect(second.value == after)
}

@Test func aPollTakenAwayBeforeItsTurnNeverOpensAConnection() async {
    let engine = ScriptEngine()
    defer { engine.stop() }
    let link = link(engine, pace: 0.01)
    let listener = Listener(link.states())
    _ = await listener.take(1)
    let leave = DispatchSemaphore(value: 0)
    let inside = LockedInt()
    link.setTick { _ in
        inside.set(1)
        _ = leave.wait(timeout: .now() + 5)
    }
    #expect(await until { inside.value == 1 })
    // the window closes, opens and closes again while the first poll is under way: the second thread waits its turn with its flag already set
    link.setTick(nil)
    link.setTick { _ in }
    link.setTick(nil)
    leave.signal()
    #expect(await until { engine.open == 1 })
    try? await Task.sleep(for: .milliseconds(200))
    #expect(engine.connections == 2)
}

private final class Overlap: @unchecked Sendable {
    private let lock = NSLock()
    private var running = 0, most = 0, ran = 0
    func enter() { lock.lock(); running += 1; most = max(most, running); lock.unlock() }
    func exit() { lock.lock(); running -= 1; ran += 1; lock.unlock() }
    var overlap: Int { lock.lock(); defer { lock.unlock() }; return most }
    var passes: Int { lock.lock(); defer { lock.unlock() }; return ran }
}

@Test func aTickPutBackWaitsForTheOneTakenAwayToFinishSoThePollerHasOneThread() async {
    let engine = ScriptEngine()
    defer { engine.stop() }
    let link = link(engine, pace: 0.01)
    let listener = Listener(link.states())
    _ = await listener.take(1)
    let inside = LockedInt(), leave = DispatchSemaphore(value: 0)
    let count = Overlap()
    let firstPass = Mutex2(1)
    link.setTick { _ in
        count.enter()
        defer { count.exit() }
        if firstPass.take() {
            inside.set(1)
            _ = leave.wait(timeout: .now() + 5)
        }
    }
    #expect(await until { inside.value == 1 })
    // the window closed and opened again while the poll was under way
    link.setTick(nil)
    link.setTick { _ in count.enter(); count.exit() }
    try? await Task.sleep(for: .milliseconds(150))
    leave.signal()
    #expect(await until { count.passes >= 3 })
    #expect(count.overlap == 1)
}

private final class Mutex2: @unchecked Sendable {
    private let lock = NSLock()
    private var count: Int
    init(_ count: Int) { self.count = count }
    /// True the first `count` times.
    func take() -> Bool { lock.lock(); defer { lock.unlock() }; defer { count = max(count - 1, 0) }; return count > 0 }
}
