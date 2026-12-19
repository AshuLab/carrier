import Foundation
@testable import CarrierCore

/// A sessions service on a Unix socket that pushes and that the test drives: it answers `list` and `events` from what the test sets, takes `subscribe` (keeping what each connection
/// subscribed to, as the real service does) and pushes the notices the test asks for. It counts every request by name and keeps them in order.
final class LiveHost: @unchecked Sendable {
    private let lock = NSLock()
    private let writing = NSLock()
    private var connected = 0
    private var asked: [String: Int] = [:]
    private var log: [String] = []
    private var activeIds: [String] = []
    private var cursors: [String: Int] = [:]
    private var revision = 1
    private var sets: [(sessions: Bool, ids: [String])] = []
    /// The `fileSessionIds` of each `subscribe`, in order (empty when it named none).
    private var fileSets: [[String]] = []
    private var subscriptions: [Int32: (sessions: Bool, ids: [String])] = [:]
    /// The projects the host lists, the revision it gives them, how long it holds each `listProjects` and which connections subscribed to them (docs/adr/server/0081).
    private var projectPaths: [String] = []
    private var projectsRevision = 1
    private var projectsDelay: TimeInterval = 0
    private var projectListeners: Set<Int32> = []
    private var projectSets = 0
    private var changeAfterSubscribe: [String]?
    private var open: [ServerConnection] = []
    /// Set by `stop` before the open connections are shut down: one that is taken after is not served, so a stopped host is not found alive by a client that was already on its way.
    private var stopped = false
    private var delay: TimeInterval = 0
    private var before: String?
    private(set) var server: TestServer!

    init(path: String? = nil) {
        let hello = "{\"event\":\"hello\",\"protocol\":3,\"pid\":42,\"startedAt\":1000,\"version\":\"x\"}\n"
        server = TestServer(path: path) { [self] connection in
            guard locked({ if stopped == false { connected += 1; open.append(connection) }; return stopped == false }) else { return }
            defer { locked { open.removeAll { $0.fd == connection.fd }; subscriptions[connection.fd] = nil; projectListeners.remove(connection.fd) } }
            say(connection, hello)
            while let line = connection.readLine() {
                let request = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any]
                guard let id = request?["id"] as? Int, let command = request?["cmd"] as? String else { return }
                locked { asked[command, default: 0] += 1; log.append(command) }
                switch command {
                case "list":
                    // the answer is what the host held when it was asked, however long it is held
                    let wanted = request?["archived"] as? Bool ?? false
                    let rows = locked { wanted ? [] : activeIds }.map(row).joined(separator: ",")
                    let held = locked { delay }
                    if held > 0 { Thread.sleep(forTimeInterval: held) }
                    if let notice = locked({ before }) { say(connection, notice + "\n") }
                    say(connection, "{\"id\":\(id),\"ok\":true,\"data\":{\"sessions\":[\(rows)]}}\n")
                case "listProjects":
                    let (paths, rev, held) = locked { (projectPaths, projectsRevision, projectsDelay) }
                    if held > 0 { Thread.sleep(forTimeInterval: held) }
                    let rows = paths.map { "{\"path\":\"\($0)\",\"origin\":\"added\",\"status\":\"ok\",\"isGit\":false,\"repo\":null}" }.joined(separator: ",")
                    say(connection, "{\"id\":\(id),\"ok\":true,\"data\":{\"rev\":\"r\(rev)\",\"projects\":[\(rows)]}}\n")
                case "subscribe":
                    let wanted = (sessions: request?["sessions"] as? Bool ?? false, ids: request?["sessionIds"] as? [String] ?? [])
                    locked { fileSets.append(request?["fileSessionIds"] as? [String] ?? []) }
                    let projects = request?["projects"] as? Bool ?? false
                    let (rev, known, held) = locked { () -> (Int, [String: Int], Int) in
                        sets.append(wanted)
                        subscriptions[connection.fd] = wanted
                        if projects { projectListeners.insert(connection.fd) } else { projectListeners.remove(connection.fd) }
                        projectSets += projects ? 1 : 0
                        return (revision, cursors.filter { wanted.ids.contains($0.key) }, projectsRevision)
                    }
                    var answer: [String: Any] = ["rev": rev, "cursors": known]
                    if projects { answer["projectsRev"] = "r\(held)" }
                    let body = try? JSONSerialization.data(withJSONObject: answer, options: .sortedKeys)
                    // a change at the moment of the subscribe: its notice follows the answer in the same write, so the connection has both before the one that asked has gone on
                    let change = projects ? locked({ () -> (rev: Int, paths: [String])? in
                        guard let paths = changeAfterSubscribe else { return nil }
                        changeAfterSubscribe = nil
                        projectPaths = paths
                        projectsRevision += 1
                        return (projectsRevision, paths)
                    }) : nil
                    let notice = change.map { "{\"event\":\"changed\",\"topic\":\"projects\",\"rev\":\"r\($0.rev)\"}\n" } ?? ""
                    say(connection, "{\"id\":\(id),\"ok\":true,\"data\":\(String(decoding: body ?? Data(), as: UTF8.self))}\n" + notice)
                case "events":
                    let session = request?["sessionId"] as? String ?? ""
                    let after = request?["after"] as? Int ?? 0
                    let cursor = locked { cursors[session] ?? 0 }
                    let events = (after < cursor ? Array((after + 1)...cursor) : []).map { "{\"id\":\($0),\"at\":1,\"kind\":\"user\",\"text\":\"e\($0)\"}" }.joined(separator: ",")
                    say(connection, "{\"id\":\(id),\"ok\":true,\"data\":{\"events\":[\(events)],\"cursor\":\(cursor),\"streaming\":{\"id\":0,\"from\":0,\"text\":\"\"},\"session\":{\"state\":\"idle\",\"live\":true,\"agent\":\"claude\",\"archived\":false}}}\n")
                case "hostInfo":
                    say(connection, "{\"id\":\(id),\"ok\":true,\"data\":{\"home\":\"/h\",\"projectsFolder\":\"/h/p\",\"carrierFolder\":\"/h/.carrier\",\"hostname\":\"x\"}}\n")
                default:
                    say(connection, "{\"id\":\(id),\"ok\":true,\"data\":{}}\n")
                }
            }
        }
    }

    private func row(_ id: String) -> String {
        "{\"id\":\"\(id)\",\"agent\":\"claude\",\"harness\":\"claude\",\"folder\":\"/w\",\"title\":\"t\",\"state\":\"idle\",\"createdAt\":1,\"lastActiveAt\":2,\"archived\":false,\"live\":true}"
    }

    private func say(_ connection: ServerConnection, _ text: String) { writing.withLock { connection.send(text) } }
    private func locked<Value>(_ body: () -> Value) -> Value { lock.lock(); defer { lock.unlock() }; return body() }

    var path: String { server.path }
    var connections: Int { locked { connected } }
    func asks(_ command: String) -> Int { locked { asked[command, default: 0] } }
    /// Every request in the order it came.
    var requests: [String] { locked { log } }
    /// What each `subscribe` asked for, in order.
    var subscribeSets: [(sessions: Bool, ids: [String])] { locked { sets } }
    /// The sessions whose files each `subscribe` asked for, in order.
    var subscribeFileSets: [[String]] { locked { fileSets } }
    func set(active: [String]) { locked { activeIds = active } }
    func hold(lists seconds: TimeInterval) { locked { delay = seconds } }
    /// Says this line, as a notice, just before the reply to each `list`.
    func say(beforeEachListReply line: String?) { locked { before = line } }

    /// The projects the host lists from now on, with another revision; nobody is told (`notifyProjects`).
    func set(projects paths: [String]) { locked { projectPaths = paths; projectsRevision += 1 } }
    /// The projects change as the next subscribe to them is answered: the answer says the revision before, and the notice of the change comes right behind it.
    func change(projectsAfterTheNextSubscribe paths: [String]) { locked { changeAfterSubscribe = paths } }
    func hold(projects seconds: TimeInterval) { locked { projectsDelay = seconds } }
    /// How many `subscribe` asked for the projects, and how many connections are subscribed to them now.
    var projectSubscribes: Int { locked { projectSets } }
    var projectListening: Int { locked { projectListeners.count } }

    /// The projects changed: a `projects` notice with the revision they have to each connection subscribed to them.
    func notifyProjects() {
        let (rev, targets) = locked { () -> (Int, [ServerConnection]) in (projectsRevision, open.filter { projectListeners.contains($0.fd) }) }
        targets.forEach { say($0, "{\"event\":\"changed\",\"topic\":\"projects\",\"rev\":\"r\(rev)\"}\n") }
    }

    /// The list changed: a `sessions` notice to each connection subscribed to it.
    func notifySessions() {
        let (rev, targets) = locked { () -> (Int, [ServerConnection]) in
            revision += 1
            return (revision, open.filter { subscriptions[$0.fd]?.sessions == true })
        }
        targets.forEach { say($0, "{\"event\":\"changed\",\"topic\":\"sessions\",\"rev\":\(rev)}\n") }
    }

    /// The session has events up to `cursor`: a `session` notice to each connection subscribed to it.
    func notify(session: String, cursor: Int) {
        let targets = locked { () -> [ServerConnection] in
            cursors[session] = cursor
            return open.filter { subscriptions[$0.fd]?.ids.contains(session) == true }
        }
        targets.forEach { say($0, "{\"event\":\"changed\",\"topic\":\"session\",\"sessionId\":\"\(session)\",\"cursor\":\(cursor)}\n") }
    }

    /// The session has events up to `cursor` and no notice says so (a notice that was lost).
    func setCursor(_ session: String, _ cursor: Int) { locked { cursors[session] = cursor } }

    /// Any line, to every connection that is open.
    func push(_ line: String) {
        let targets = locked { open }
        targets.forEach { say($0, line + "\n") }
    }

    /// What is connected is closed; the host still takes a connection.
    func closeConnections() { locked { open.forEach { _ = Darwin.shutdown($0.fd, SHUT_RDWR) } } }

    /// The host goes away: it closes what is connected and no longer takes a connection.
    func stop() {
        locked { stopped = true }
        server.stop()
        locked { open.forEach { _ = Darwin.shutdown($0.fd, SHUT_RDWR) } }
    }
}
