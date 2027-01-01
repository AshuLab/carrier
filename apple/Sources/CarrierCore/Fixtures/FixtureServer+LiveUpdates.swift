import CryptoKit
import Foundation

/// What the fixture's sessions socket keeps for the host's notices: which connection subscribed to what, the list's revision, and every set a `subscribe` replaced.
final class FixtureLive: @unchecked Sendable {
    struct Subscription: Equatable {
        var sessions = false
        var ids: Set<String> = []
        var offers = false
        var projects = false
        var engineConfig = false
        /// The sessions whose folders the connection is told changes of (`fileSessionIds`).
        var files: Set<String> = []
    }

    private let lock = NSLock()
    private var subscribers: [Int32: Subscription] = [:]
    private var engine: Set<Int32> = []
    private var revision = 1
    private var sets: [Subscription] = []
    /// The revision of the projects list each connection subscribed to it was last told, in the reply of its `subscribe` or in a notice.
    private var projectsTold: [Int32: String] = [:]
    /// The same for the engine config.
    private var engineConfigTold: [Int32: String] = [:]
    /// Writes of replies and of notices to one socket never interleave inside a line.
    let writing = NSLock()

    func subscribe(_ fd: Int32, _ subscription: Subscription) -> Int {
        lock.withLock {
            subscribers[fd] = subscription
            sets.append(subscription)
            return revision
        }
    }

    func drop(_ fd: Int32) {
        lock.withLock {
            subscribers[fd] = nil
            engine.remove(fd)
            projectsTold[fd] = nil
            engineConfigTold[fd] = nil
        }
    }

    /// Tells that `fd` now holds the engine config's revision `rev`.
    func told(engineConfig rev: String, to fd: Int32) { lock.withLock { engineConfigTold[fd] = rev } }

    /// The connections subscribed to the engine config that were not told `rev` yet, which are now told it.
    func listeningToEngineConfig(notToldYet rev: String) -> [Int32] {
        lock.withLock {
            let behind = subscribers.filter { $0.value.engineConfig && engineConfigTold[$0.key] != rev }.map(\.key)
            for fd in behind { engineConfigTold[fd] = rev }
            return behind
        }
    }

    /// Tells that `fd` now holds the projects' revision `rev`.
    func told(projects rev: String, to fd: Int32) { lock.withLock { projectsTold[fd] = rev } }

    /// The connections subscribed to the projects that were not told `rev` yet, which are now told it.
    func listeningToProjects(notToldYet rev: String) -> [Int32] {
        lock.withLock {
            let behind = subscribers.filter { $0.value.projects && projectsTold[$0.key] != rev }.map(\.key)
            for fd in behind { projectsTold[fd] = rev }
            return behind
        }
    }

    /// `fd` is a connection of the engine's socket that asked to be told of changes.
    func subscribeEngine(_ fd: Int32) { lock.withLock { _ = engine.insert(fd) } }
    var listeningToEngine: [Int32] { lock.withLock { Array(engine) } }

    func bump() -> Int {
        lock.withLock {
            revision += 1
            return revision
        }
    }

    var all: [Int32] { lock.withLock { Array(subscribers.keys) } }
    var listeningToSessions: [Int32] { lock.withLock { subscribers.filter(\.value.sessions).map(\.key) } }
    var listeningToOffers: [Int32] { lock.withLock { subscribers.filter(\.value.offers).map(\.key) } }
    func listeners(of id: String) -> [Int32] { lock.withLock { subscribers.filter { $0.value.ids.contains(id) }.map(\.key) } }
    func listeners(ofFilesOf id: String) -> [Int32] { lock.withLock { subscribers.filter { $0.value.files.contains(id) }.map(\.key) } }
    var history: [Subscription] { lock.withLock { sets } }
    var current: [Subscription] { lock.withLock { Array(subscribers.values) } }
}

/// What the sessions socket does for the notices, as the real service does (docs/specs/server-front-door.md): `subscribe` replaces what the connection is told about,
/// and a change is announced as one line with an `event` and no `id`. The tests change the fixture's sessions and conversations with these and the notices follow.
extension FixtureServer {
    /// The commands that change what `list` or a conversation shows: the fixture announces after each, as the real service does when its sessions change.
    private static let changing: Set<String> = [
        "send", "answer", "archive", "delete", "pin", "snooze", "seen", "open", "resume", "close", "interrupt", "setOption", "rename", "switchAgent", "stopTask", "regenerateTitle", "regenerateTitles", "cancelPreparation", "retryPreparation",
    ]

    /// The reply to `subscribe`: the set of the connection becomes the one sent (an id that is not a string, or more than 50, is refused as the real service does), and the answer is the list's
    /// revision and the latest event cursor of each of those sessions that exists.
    func subscribeReply(_ id: Int, _ request: [String: Any], on fd: Int32) -> Data {
        let wanted = request["sessionIds"] as? [String] ?? []
        let files = request["fileSessionIds"] as? [String] ?? []
        guard request["sessions"] is Bool || request["sessionIds"] != nil || request["offers"] is Bool || request["projects"] is Bool || request["engineConfig"] is Bool || request["fileSessionIds"] != nil, wanted.count <= 50, files.count <= 50 else {
            return Self.refused(id, "request.invalid", "invalid request")
        }
        let projects = request["projects"] as? Bool == true
        let engineConfig = request["engineConfig"] as? Bool == true
        let rev = live.subscribe(fd, FixtureLive.Subscription(sessions: request["sessions"] as? Bool ?? false, ids: Set(wanted), offers: request["offers"] as? Bool == true, projects: projects, engineConfig: engineConfig, files: Set(files)))
        let cursors = locked { wanted.reduce(into: [String: Int]()) { cursors, session in
            if chatSessions.contains(where: { $0["id"] as? String == session }) { cursors[session] = chatConversations[session]?.events.last?["id"] as? Int ?? 0 }
        } }
        editFilesOfExplorer(in: files)
        var reply: [String: Any] = ["rev": rev, "cursors": cursors]
        if projects, let projectsRev = projectsListing()?.rev {
            live.told(projects: projectsRev, to: fd)
            reply["projectsRev"] = projectsRev
        }
        if engineConfig, let engineConfigRev = engineConfigRevision() {
            live.told(engineConfig: engineConfigRev, to: fd)
            reply["engineConfigRev"] = engineConfigRev
        }
        return Self.answer(id, reply)
    }

    /// After a command of a connection that changed something: the list changed, and so did the conversation the command named.
    func announceAfter(_ request: Data) {
        // a request may have written `projects.json`: the connections subscribed to the projects that were not told this revision are told it
        announceProjectsChanged()
        // and `engine.json`, which the same kind of request may have written
        announceEngineConfigChanged()
        guard let object = (try? JSONSerialization.jsonObject(with: request)) as? [String: Any], let cmd = object["cmd"] as? String, Self.changing.contains(cmd) else { return }
        announceSessionsChanged()
        if let session = object["sessionId"] as? String { announceEvents(of: session) }
    }

    /// Something under the session's folder changed (or its turn ended): a `files` notice with nothing else to every connection subscribed to its files.
    func announceFilesChanged(of session: String) {
        notify(live.listeners(ofFilesOf: session), #"{"event":"changed","topic":"files","sessionId":"\#(session)"}"#)
    }

    /// `list` shows something else now: a `sessions` notice to every connection subscribed to the list.
    func announceSessionsChanged() {
        let rev = live.bump()
        notify(live.listeningToSessions, #"{"event":"changed","topic":"sessions","rev":\#(rev)}"#)
    }

    /// The session has new events: a `session` notice with its latest cursor to every connection subscribed to it.
    func announceEvents(of session: String) {
        let cursor = locked { chatConversations[session]?.events.last?["id"] as? Int ?? 0 }
        notify(live.listeners(of: session), #"{"event":"changed","topic":"session","sessionId":"\#(session)","cursor":\#(cursor)}"#)
    }

    /// `listProjects` shows something else now: a `projects` notice with the revision now, to each connection subscribed to the projects that does not hold it.
    func announceProjectsChanged() {
        guard let rev = projectsListing()?.rev else { return }
        notify(live.listeningToProjects(notToldYet: rev), #"{"event":"changed","topic":"projects","rev":"\#(rev)"}"#)
    }

    /// `getEngineConfig` shows something else now: an `engineConfig` notice with the revision now, to each connection subscribed to it that does not hold it.
    func announceEngineConfigChanged() {
        guard let rev = engineConfigRevision() else { return }
        notify(live.listeningToEngineConfig(notToldYet: rev), #"{"event":"changed","topic":"engineConfig","rev":"\#(rev)"}"#)
    }

    /// Changes the listed sessions as the test says and announces it.
    func changeSessions(_ change: (inout [[String: Any]]) -> Void) {
        locked { change(&chatSessions) }
        announceSessionsChanged()
    }

    /// Adds an event to a session's conversation (with the next id) and announces it; returns the cursor.
    @discardableResult func addEvent(to session: String, _ event: [String: Any]) -> Int {
        let cursor = locked { () -> Int in
            var events = chatConversations[session]?.events ?? []
            let next = (events.last?["id"] as? Int ?? 0) + 1
            events.append(event.merging(["id": next]) { $1 })
            chatConversations[session, default: ([], "")].events = events
            return next
        }
        announceEvents(of: session)
        return cursor
    }

    /// Writes `providers.json` of the host's home as the test says and tells the connections subscribed to the offers, as the real service does after an edit through it: the revision is a digest of what `offers` answers, so a file that
    /// changes nothing the app keeps says nothing.
    func changeProviders(_ providers: [String: Any]) {
        let before = offersReply()["rev"] as? String
        if let data = try? JSONSerialization.data(withJSONObject: ["providers": providers], options: .sortedKeys) { try? data.write(to: URL(fileURLWithPath: CarrierPlaces(folder: home).providers)) }
        guard let now = offersReply()["rev"] as? String, now != before else { return }
        announceOffersChanged(rev: now)
    }

    /// The offers changed: an `offers` notice with the revision now, to every connection subscribed to them.
    func announceOffersChanged(rev: String) {
        notify(live.listeningToOffers, #"{"event":"changed","topic":"offers","rev":"\#(rev)"}"#)
    }

    /// What `offers` answers: the golden agents (each running on the account of its own name) and the accounts of the home's `providers.json`, with a digest of both as the revision.
    /// This host has scratch sessions, as `chat-offers.json` says, and the plan of that kind opens one (`openPlan`).
    func offersReply() -> [String: Any] {
        let agents = (try? JSONSerialization.jsonObject(with: chatAgents)) as? [[String: Any]] ?? []
        let file = fileObject(CarrierPlaces(folder: home).providers)
        let declared = file?["providers"] as? [String: [String: Any]] ?? [:]
        let accounts = declared.keys.sorted().map { name -> [String: Any] in
            var account: [String: Any] = ["name": name, "harness": declared[name]?["harness"] ?? "", "found": true]
            for key in ["displayName", "label", "icon", "color"] { account[key] = declared[name]?[key] }
            return account
        }
        let body = (try? JSONSerialization.data(withJSONObject: ["scratch": true, "keepBackground": true, "steer": true, "allowedHosts": true, "agents": agents, "accounts": accounts], options: .sortedKeys)) ?? Data()
        let rev = SHA256.hash(data: body).prefix(8).map { String(format: "%02x", $0) }.joined()
        return ["rev": rev, "scratch": true, "keepBackground": true, "steer": true, "allowedHosts": true, "agents": agents.map { $0.merging(["account": $0["name"] ?? ""]) { own, _ in own } }, "accounts": accounts]
    }

    /// Says a line that is not a notice of the service's kind, or one it does not know, to every connection that subscribed to anything.
    func say(_ line: String) { notify(live.all, line) }

    /// The sets of every `subscribe` the sessions socket took, in order, and what each connection that is still open is subscribed to.
    var subscriptionHistory: [FixtureLive.Subscription] { live.history }
    var subscriptionsNow: [FixtureLive.Subscription] { live.current }

    private func notify(_ connections: [Int32], _ line: String) {
        for fd in connections { _ = send(Self.line(line), to: fd) }
    }
}
