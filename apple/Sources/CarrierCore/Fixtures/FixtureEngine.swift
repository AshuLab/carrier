import Foundation
import Network

/// How the Fleet of the iPhone's fixture hosts is, for `--fixture-fleet`: `working` with epics in every state, or one of the things the list says.
public enum FixtureFleet: String, Sendable {
    case working, idle, none, paused, stopped, repo, old, connecting
}

/// The engine of a fixture host with a gateway: a WebSocket on loopback that says hello and answers what the app asks of Fleet from the host's epics in `fleet.json`.
/// What the person does changes them in memory, and whoever subscribed is told, as the engine does.
final class FixtureEngine: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "fixture-engine")
    private let lock = NSLock()
    private var open: [NWConnection] = []
    private var subscribed: [NWConnection] = []
    private var stopped = false
    /// Each epic as `timeline-epics.json` has them: its row (`active`, `queued`, `done` or `finished`), its `sessions`, its `reply` and the `events` of each session.
    private var epics: [[String: Any]]
    private var paused: Bool
    private var work: DispatchSourceTimer?
    private let refuses: Bool
    private let capabilities: [String]
    var port: UInt16 { listener.port?.rawValue ?? 0 }

    private static let rows = ["active", "queued", "done", "finished"]

    /// `epics` have their times as of now. `delay` is how long it takes to say hello.
    init(epics: [[String: Any]], paused: Bool = false, refuses: Bool = false, old: Bool = false, delay: TimeInterval = 0) throws {
        (self.epics, self.paused, self.refuses) = (epics.map(Self.long), paused, refuses)
        capabilities = [
            "sessions", "events", "epic", "resumeEpic", "resumeFromStage", "resumeReviewerOptions", "resumeWithAnswer", "waitForQuota", "refreshEpic", "subscribe",
        ] + (old ? [] : ["claims"])
        let options = NWProtocolWebSocket.Options()
        options.autoReplyPing = true
        let parameters = NWParameters.tcp
        parameters.defaultProtocolStack.applicationProtocols.insert(options, at: 0)
        parameters.requiredInterfaceType = .loopback
        listener = try NWListener(using: parameters, on: .any)
        listener.newConnectionHandler = { [self] connection in
            guard lock.withLock({ if stopped == false { open.append(connection) }; return stopped == false }) else { return connection.cancel() }
            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + delay) { [self] in
                say(connection, ["event": "hello", "protocol": 3, "pid": 0, "startedAt": 0, "version": "fixture", "capabilities": capabilities] as [String: Any])
                receive(connection)
            }
        }
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success else { throw ControlError.timeout }
        let work = DispatchSource.makeTimerSource(queue: queue)
        work.schedule(deadline: .now() + 3, repeating: 3)
        work.setEventHandler { [weak self] in self?.goOn() }
        work.resume()
        self.work = work
    }

    /// `epic` with the sessions at work long enough to scroll.
    private static func long(_ epic: [String: Any]) -> [String: Any] {
        var epic = epic
        guard let live = epic["live"] as? [[String: Any]], var events = epic["events"] as? [String: Any] else { return epic }
        for id in live.compactMap({ $0["executionId"] as? String }) {
            guard var done = events[id] as? [[String: Any]], let last = done.last?["id"] as? Int else { continue }
            done += (1...40).map { ["id": last + $0, "at": Date().epochMilliseconds, "kind": "say", "text": "Looked at part \($0) of the change."] }
            events[id] = done
        }
        epic["events"] = events
        return epic
    }

    /// The agents at work do one thing more, and whoever subscribed is told.
    private func goOn() {
        let told = lock.withLock { () -> [NWConnection] in
            for at in epics.indices {
                guard var live = epics[at]["live"] as? [[String: Any]], live.isEmpty == false, var events = epics[at]["events"] as? [String: Any] else { continue }
                for agent in live.indices {
                    guard let id = live[agent]["executionId"] as? String, var done = events[id] as? [[String: Any]], let last = done.last?["id"] as? Int else { continue }
                    let (now, file) = (Date().epochMilliseconds, "src/list/page-\(done.count).ts")
                    done.append(["id": last + 1, "at": now, "kind": "say", "text": "Reading \(file) before the next change."])
                    events[id] = done
                    live[agent]["last"] = ["kind": "tool_start", "text": "Read \(file)", "at": now] as [String: Any]
                }
                (epics[at]["live"], epics[at]["events"]) = (live, events)
            }
            return subscribed
        }
        told.forEach { say($0, ["event": "changed", "topic": "engine"]) }
    }

    func stop() {
        work?.cancel()
        let connections = lock.withLock { () -> [NWConnection] in
            stopped = true
            return open
        }
        listener.cancel()
        connections.forEach { $0.cancel() }
    }

    private func say(_ connection: NWConnection, _ object: [String: Any]) {
        guard let body = try? JSONSerialization.data(withJSONObject: object, options: .sortedKeys) else { return }
        let context = NWConnection.ContentContext(identifier: "text", metadata: [NWProtocolWebSocket.Metadata(opcode: .text)])
        connection.send(content: body, contentContext: context, isComplete: true, completion: .contentProcessed { _ in })
    }

    private func receive(_ connection: NWConnection) {
        connection.receiveMessage { [self] data, _, _, error in
            guard error == nil, let data, data.isEmpty == false else {
                lock.withLock { subscribed.removeAll { $0 === connection } }
                return connection.cancel()
            }
            if let request = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let id = request["id"] as? Int, let command = request["cmd"] as? String {
                if command == "subscribe" { lock.withLock { subscribed.append(connection) } }
                let (answer, changed) = lock.withLock { reply(command, request) }
                say(connection, answer.merging(["id": id]) { $1 })
                if changed { lock.withLock { subscribed }.forEach { say($0, ["event": "changed", "topic": "engine"]) } }
            }
            receive(connection)
        }
    }

    /// The reply, and whether the request changed what the snapshot says. Under the lock.
    private func reply(_ command: String, _ request: [String: Any]) -> ([String: Any], Bool) {
        func ok(_ data: Any? = nil) -> [String: Any] { data.map { ["ok": true, "data": $0] } ?? ["ok": true] }
        let refused: [String: Any] = ["ok": false, "error": "there is no such epic", "code": "epic.unknown"]
        let at = epics.firstIndex { epic in
            let row = Self.rows.compactMap { epic[$0] as? [String: Any] }.first
            return row?["issue"] as? Int == request["issue"] as? Int && row?["repo"] as? String == request["repo"] as? String
        }
        switch command {
        case "snapshot": return (ok(snapshot()), false)
        case "subscribe", "refreshEpic", "checkNow": return (ok(), false)
        case "pause", "resume":
            paused = command == "pause"
            return (ok(), true)
        case "sessions": return (at.map { ok(["sessions": epics[$0]["sessions"] ?? []]) } ?? refused, false)
        case "epic": return (at.flatMap { epics[$0]["reply"] }.map { ok($0) } ?? refused, false)
        case "events":
            let id = request["executionId"] as? String ?? "", after = request["after"] as? Int ?? 0
            guard let epic = epics.first(where: { ($0["events"] as? [String: Any])?[id] != nil }), let events = (epic["events"] as? [String: Any])?[id] as? [[String: Any]] else { return (refused, false) }
            let fresh = events.filter { ($0["id"] as? Int ?? 0) > after }
            let running = (epic["sessions"] as? [[String: Any]])?.contains { $0["executionId"] as? String == id && $0["status"] as? String == "running" } == true
            return (ok(["events": fresh, "next": events.last?["id"] ?? after, "running": running, "structured": true] as [String: Any]), false)
        case "resumeEpic", "waitForQuota":
            guard let at, var row = epics[at]["active"] as? [String: Any], row["status"] as? String == "needs_human" else { return (refused, false) }
            if command == "waitForQuota" {
                row["resumeAt"] = row["quotaBackAt"] ?? Date().epochMilliseconds + 3_600_000
            } else {
                row = row.filter { $0.key.hasPrefix("needsHuman") == false && ["positions", "resumeAt", "quotaBackAt", "finishedAt", "preparing"].contains($0.key) == false }
                (row["status"], row["stageSince"]) = ("running", Date().epochMilliseconds)
            }
            epics[at]["active"] = row
            return (ok(), true)
        default: return (["ok": false, "error": "unknown request", "code": "request.invalid"], false)
        }
    }

    private func snapshot() -> [String: Any] {
        func rows(_ name: String) -> [Any] { epics.compactMap { $0[name] } }
        let agents = ["author": ["harness": "claude", "model": "claude-sonnet-5-6"], "reviewer": ["harness": "codex", "model": "gpt-5"]]
        let now = Date().epochMilliseconds
        let repos = Set(epics.compactMap { epic in Self.rows.compactMap { (epic[$0] as? [String: Any])?["repo"] as? String }.first }).sorted()
        return [
            "now": now, "slots": ["busy": epics.count { ($0["active"] as? [String: Any])?["status"] as? String == "running" }, "total": 2], "startedAt": now - 86_400_000, "repos": repos.count,
            "nextCheckAt": now + 60_000, "paused": paused, "epics": rows("active"), "queue": rows("queued"), "done": rows("done"), "finished": rows("finished"),
            "sessions": epics.flatMap { $0["live"] as? [Any] ?? [] },
            "watched": repos.enumerated().map { index, repo in
                ["repo": repo, "ok": (refuses && index == 0) == false, "error": refuses && index == 0 ? "GitHub does not give it access" : NSNull(), "agents": agents] as [String: Any]
            },
        ]
    }

    /// The epics of each host of `fleet.json` as `fleet` has them, by the host's name, with their times moved so that the file's `now` is now.
    static func epics(in folder: String, as fleet: FixtureFleet) -> [String: [[String: Any]]] {
        guard fleet != .none, let file = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: folder + "/fleet.json")))) as? [String: Any],
            let then = file["now"] as? Int, let hosts = file["hosts"] as? [String: [[String: Any]]]
        else { return [:] }
        let ahead = Date().epochMilliseconds - then
        func moved(_ value: Any) -> Any {
            switch value {
            case let object as [String: Any]: object.mapValues(moved)
            case let list as [Any]: list.map(moved)
            // every time of the file is within a month of its `now`, and nothing else is
            case let number as Int where abs(number - then) < 30 * 86_400_000: number + ahead
            default: value
            }
        }
        return hosts.mapValues { epics in
            epics.compactMap { moved($0) as? [String: Any] }.filter { fleet != .idle || $0["done"] != nil || $0["finished"] != nil }
        }
    }
}
