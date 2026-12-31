import CryptoKit
import Foundation
import Network
import Synchronization

/// The other hosts of `--fixture-hosts` (docs/adr/server/0078): Mac Studio and build-box, each a WebSocket on loopback that says hello and answers `list`, `events`, `offers`, `harnessModels`, `getSessionsSettings`, `usage` and `subscribe` from `hosts.json` (a conversation's `events`, `send`, `interrupt`, `answer`, `setOption`, `switchAgent`, `retryPreparation` and `cancelPreparation` are `FixtureChats`), registered in the
/// registry as remote hosts, so the window can be looked at with several hosts and no second Mac. `down` stops Mac Studio a few seconds after the launch, so its last rows stay on screen as a host that does not
/// answer keeps them; `reading` makes build-box say hello only after a while, so the window shows it being read first. This Mac's own extra sessions are `thisMac`, for `FixtureServer`.
/// A host with an `access` in `hosts.json` (the iPhone's, which has no This Mac) plays `carrier server`'s gateway as well, in front of its WebSocket: `"open"` answers `GET /info` and lets anyone in, `"token"` answers 401 to whoever does not send
/// `Authorization: Bearer <FixtureHosts.token>`, and `"down"` has nobody listening at all.
public final class FixtureHosts: @unchecked Sendable {
    /// The token the fixture host with `"access": "token"` accepts; a fixture's, never a secret.
    public static let token = "fixture-token"
    /// Where a host that is `"down"` would be: a loopback port nobody listens on, so the connection is refused at once.
    private static let nobody = "ws://127.0.0.1:1"

    /// Where the fixture hosts' words are: `hosts.json` in the fixtures folder.
    public struct Plan {
        public let thisMac: [[String: Any]]
        let fleet: FixtureFleet
        /// The epics of each host's engine, by the host's name; a host with none has no Fleet.
        let fleets: [String: [[String: Any]]]
        let hosts: [(name: String, icon: HostIcon, color: HostColor?, sessions: [[String: Any]], offers: [String: Any], harnessModels: [String: Any], settings: [String: Any], usage: [String: Any], serverId: String?, access: String?, book: [String: Any])]

        /// `generated` adds that many sessions to every host that answers, in a dozen projects and every state, for looking at a long list; `empty` leaves every host with none, for the empty list, and `noProjects` with no project.
        public init(fixtures: String, generated: Int = 0, empty: Bool = false, noProjects: Bool = false, fleet: FixtureFleet = .working) throws {
            self.fleet = fleet
            fleets = FixtureEngine.epics(in: fixtures, as: fleet)
            let path = fixtures + "/hosts.json"
            guard let file = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path)))) as? [String: Any], let hosts = file["hosts"] as? [[String: Any]]
            else { throw FixtureError.unreadable(path) }
            let now = Int(Date().timeIntervalSince1970 * 1000)
            thisMac = (file["thisMac"] as? [[String: Any]] ?? []).map { FixtureServer.relativeTimes($0, nowMs: now) }
            self.hosts = hosts.compactMap { host in
                guard let name = host["name"] as? String else { return nil }
                let given = empty ? [] : host["sessions"] as? [[String: Any]] ?? []
                let sessions = (given + (host["access"] as? String == "down" || empty ? [] : Self.generate(generated, host: host["name"] as? String ?? ""))).map { FixtureServer.relativeTimes($0, nowMs: now) }
                return (name, HostIcon(rawValue: host["icon"] as? String ?? "") ?? .carrier, (host["color"] as? String).flatMap(HostColor.init(rawValue:)), sessions, host["offers"] as? [String: Any] ?? [:], host["harnessModels"] as? [String: Any] ?? [:], host["sessionsSettings"] as? [String: Any] ?? [:], Self.relativeUsage(host["usage"] as? [String: Any] ?? [:], nowMs: now), host["serverId"] as? String, host["access"] as? String, noProjects ? host.filter { $0.key != "projects" } : host)
            }
        }

        /// A host's `usage` of `hosts.json` with its times as of now, so a reset is ahead and the last day is today: a window's `resetsIn` (milliseconds from now) and a day's `daysAgo`.
        private static func relativeUsage(_ usage: [String: Any], nowMs: Int) -> [String: Any] {
            var usage = usage
            let day = DateFormatter()
            (day.locale, day.dateFormat) = (Locale(identifier: "en_US_POSIX"), "yyyy-MM-dd")
            if let quotas = usage["quotas"] as? [[String: Any]] {
                usage["quotas"] = quotas.map { quota in
                    var quota = quota
                    quota["windows"] = (quota["windows"] as? [[String: Any]])?.map { window in
                        var window = window
                        if let ms = window.removeValue(forKey: "resetsIn") as? Int { window["resetsAt"] = nowMs + ms }
                        return window
                    } ?? []
                    return quota
                }
            }
            if let daily = usage["daily"] as? [[String: Any]] {
                usage["daily"] = daily.map { entry in
                    var entry = entry
                    if let ago = entry.removeValue(forKey: "daysAgo") as? Int { entry["date"] = day.string(from: Date(timeIntervalSince1970: Double(nowMs) / 1000 - Double(ago) * 86_400)) }
                    return entry
                }
            }
            return usage
        }

        /// `count` sessions of a host, in a dozen projects, with a mix of states, agents, branches, pins, unread ones and archived ones, each with an id and a time of its own.
        private static func generate(_ count: Int, host: String) -> [[String: Any]] {
            let projects = ["api-core", "carrier", "scheduler", "web", "docs", "billing", "mobile", "infra", "search", "analytics", "auth-service", "design-system"]
            let verbs = ["Fix", "Refactor", "Index", "Migrate", "Document", "Profile", "Review", "Port", "Trim", "Cache"]
            let things = ["the login redirect", "the build pipeline", "large repos", "retry logic", "the settings page", "a flaky test", "the queue worker", "date handling", "the release notes", "error pages"]
            return (0..<count).map { index in
                let project = projects[index % projects.count]
                let state = ["idle", "idle", "idle", "idle", "idle", "idle", "idle", "working", "waiting_approval"][index % 9]
                var session: [String: Any] = [
                    "id": String(format: "c4%06x-0000-4000-8000-%012x", index, host.utf8.reduce(0) { ($0 &* 31 &+ Int($1)) & 0xffffff }),
                    "agent": index % 3 == 0 ? "codex" : "claude", "harness": index % 3 == 0 ? "codex" : "claude",
                    "folder": "/Users/dev/\(project)", "workspace": ["kind": "folder"], "title": "\(verbs[index % verbs.count]) \(things[(index / 3) % things.count]) \(index)",
                    "nativeId": "g-\(index)", "state": state, "createdAgo": 86_400_000 * 3, "lastActiveAgo": 120_000 + index * 420_000, "archived": index % 11 == 5, "live": index % 4 != 0,
                ]
                if index % 7 == 3 { session["pinned"] = true }
                if index % 10 == 4 { session["snoozedIn"] = 3_600_000 + index * 60_000 }
                if state == "idle" && index % 5 == 1 { session["seenAgo"] = 86_400_000 }
                if index % 6 == 2 { session["workspace"] = ["kind": "worktree", "base": "/Users/dev/\(project)", "branch": "feat/\(project)-\(index)", "from": "main"] }
                return session
            }
        }
    }

    /// The colors the plan gives its hosts, by host id: a host with a color shows without the person choosing one.
    public private(set) var colors: [String: HostColor] = [:]

    private let servers: [FixtureHostServer]
    private let extras = Mutex<[FixtureHostServer]>([])

    /// Starts each host's server and adds it to `registry`; throws when one cannot listen.
    public init(plan: Plan, registry: ServerRegistry, down: Bool, reading: Bool) throws {
        var servers: [FixtureHostServer] = []
        var engines = 0
        for (index, host) in plan.hosts.enumerated() {
            var url = Self.nobody
            if host.access != "down" {
                let server = try FixtureHostServer(sessions: host.sessions, offers: host.offers, harnessModels: host.harnessModels, settings: host.settings, usage: host.usage, name: host.name, serverId: host.serverId, book: host.book, helloDelay: reading && index == 1 ? 4 : 0)
                if let access = host.access {
                    // what `--fixture-fleet` shows is of one host, and the other goes on working
                    let first = engines == 0
                    let engine = try plan.fleets[host.name].map {
                        try FixtureEngine(epics: $0, paused: plan.fleet == .paused && first, refuses: plan.fleet == .repo && first, old: plan.fleet == .old && first == false, delay: plan.fleet == .connecting && first == false ? 3600 : 0)
                    }
                    if engine != nil { engines += 1 }
                    try server.placeGate(token: access == "token" ? Self.token : nil, serverId: host.serverId ?? "fixture-\(host.name)", engine: engine)
                    // it ran, so what it said stays
                    if plan.fleet == .stopped, engine != nil, first == false { DispatchQueue.global().asyncAfter(deadline: .now() + 4) { server.stopEngine() } }
                }
                servers.append(server)
                url = server.url
            }
            let record = try registry.add(name: host.name, address: url, token: "", icon: host.icon, color: host.color, serverId: host.serverId)
            if let color = host.color { colors[record.id.uuidString] = color }
        }
        self.servers = servers
        // Mac Studio answers at first and then goes quiet: its rows stay, dimmed
        if down, let studio = servers.first { DispatchQueue.global().asyncAfter(deadline: .now() + 8) { studio.stop() } }
    }

    public func stop() {
        servers.forEach { $0.stop() }
        extras.withLock { $0.forEach { $0.stop() } }
    }

    /// A server that says `protocolVersion`, a protocol the app does not speak, in its hello and in its `GET /info`, and lists nothing, for the "different version" state; it is not in the registry. Its address, `ws://127.0.0.1:<port>`.
    public func serverOnProtocol(_ protocolVersion: Int, serverId: String) throws -> URL {
        let server = try FixtureHostServer(sessions: [], offers: [:], harnessModels: [:], settings: [:], usage: [:], name: "older", serverId: serverId, helloDelay: 0, protocolVersion: protocolVersion)
        try server.placeGate(token: nil, serverId: serverId, version: "0.1.0")
        extras.withLock { $0.append(server) }
        guard let url = URL(string: server.url) else { throw ControlError.badLine }
        return url
    }

    /// Every host that answered goes quiet at once: nothing answers any more, and the last rows stay.
    public func stopAll() { servers.forEach { $0.stop() } }

    /// Mac Studio goes quiet at once (what `down` does after a while).
    public func stopFirst() { servers.first?.stop() }
}

/// One fixture host on loopback.
private final class FixtureHostServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "fixture-host")
    private let lock = NSLock()
    private var connections: [NWConnection] = []
    /// Set by `stop` before anything is closed: the reconnect of a connection that was just closed finds nobody, instead of being served by a listener that is still closing.
    private var stopped = false
    /// The sessions the host lists; the person's marks on them change with `pin`, `snooze` and `seen`, under `lock`.
    private var sessions: [[String: Any]]
    /// The unsent New session drafts it keeps (FixtureHosts+Drafts.swift), under `lock`.
    private var drafts: [[String: Any]] = []
    /// The connections that asked to be told when the list changes.
    private var listeners: [NWConnection] = []
    /// The connections that asked to be told when a session's conversation changes, with the sessions each follows (`subscribe`'s `sessionIds`).
    private var followers: [(connection: NWConnection, ids: Set<String>)] = []
    /// What `allowHost` kept, after those of the host's `allowedHosts` in `hosts.json`, under `lock`.
    private var allowedHosts: [[String: Any]] = []
    /// The revision of the list: `subscribe` says 1, each mark makes the next.
    private var revision = 1
    /// What is chosen for the calls of phones (FixtureHosts+Call.swift), under `lock`.
    private var calls = FixtureCallSettings()
    /// How many worktree names were suggested, so each ask is another name.
    private var suggestions = 0
    /// What the host says of its agents and accounts (`hosts.json`'s `offers`), with the revision it works out.
    private let offers: [String: Any]
    /// The models its CLI lists for a harness as a role names them (`hosts.json`'s `harnessModels`, by harness).
    private let harnessModels: [String: Any]
    /// What the host says its `sessions.json` holds (`hosts.json`'s `sessionsSettings`: its own defaults for a new session, which are not This Mac's), with the built-in defaults under it.
    private let settings: [String: Any]
    /// What the host answers to `usage` for any filter (`hosts.json`'s `usage`: its own accounts' limits, not This Mac's); a host with none says it has no accounts.
    private let usage: [String: Any]
    private let helloDelay: TimeInterval
    /// What the host's entry of `hosts.json` says of its projects and folders (`projects`, `workspaces`), which a new session reads (FixtureHosts+NewSession.swift).
    private let book: [String: Any]
    private let projectPages: FixtureProjectPages
    private let uploads = FixtureUploads()
    /// Where the files it is sent go, a folder of its own that ends with it.
    private let pending = NSTemporaryDirectory() + "carrier-fixture-pending-\(UUID().uuidString)"
    private let name: String
    /// The id the host says in `hostInfo` (`hosts.json`'s `serverId`); a host with none refuses `hostInfo` like any request it does not know, so it has no id and is never the same server as another.
    private let serverId: String?
    /// The gateway in front of it, when the host plays one (`FixtureHosts`' `access`): clients come to it and not to the listener.
    private var gate: FixtureGate?
    /// The protocol its hello and its gate's `/info` say.
    private let protocolVersion: Int
    var url: String { "ws://127.0.0.1:\(gate?.port ?? listener.port?.rawValue ?? 0)" }

    /// The conversations of its sessions (FixtureHosts+Chat.swift): they change the list's entries and delete sessions through the host, which tells whoever follows the list.
    private lazy var chats = FixtureChats(
        session: { [self] id in lock.withLock { sessions.first { $0["id"] as? String == id } } },
        update: { [self] id, fields in
            changed { guard let at = sessions.firstIndex(where: { $0["id"] as? String == id }) else { return false }
                for (key, value) in fields { sessions[at][key] = value }
                return true }
        },
        delete: { [self] id in
            changed { guard let at = sessions.firstIndex(where: { $0["id"] as? String == id }) else { return false }
                sessions.remove(at: at)
                return true }
        },
        announce: { [self] id, cursor in
            let told = lock.withLock { followers.filter { $0.ids.contains(id) }.map(\.connection) }
            for follower in told { say(follower, #"{"event":"changed","topic":"session","sessionId":"\#(id)","cursor":\#(cursor)}"#) }
        })

    private func session(id: String) -> [String: Any]? { lock.withLock { sessions.first { $0["id"] as? String == id } } }

    /// Runs `change` under the lock and, when it changed the list, says so to the connections that follow it.
    private func changed(_ change: () -> Bool) {
        let told = lock.withLock { () -> (Int, [NWConnection])? in
            guard change() else { return nil }
            revision += 1
            return (revision, listeners)
        }
        if let (rev, listeners) = told { for listener in listeners { say(listener, #"{"event":"changed","topic":"sessions","rev":\#(rev)}"#) } }
    }

    init(sessions: [[String: Any]], offers: [String: Any], harnessModels: [String: Any], settings: [String: Any], usage: [String: Any], name: String, serverId: String?, book: [String: Any] = [:], helloDelay: TimeInterval, protocolVersion: Int = 3) throws {
        self.sessions = sessions
        self.book = book
        allowedHosts = book["allowedHosts"] as? [[String: Any]] ?? []
        projectPages = FixtureProjectPages(book: book)
        self.name = name
        self.serverId = serverId
        self.usage = ["summary": ["tokens": [String: Int](), "costUsd": 0, "turns": 0] as [String: Any]].merging(usage) { $1 }
        self.harnessModels = harnessModels
        let builtIn: [String: Any] = ["archiveAfterDays": 15, "deleteAfterDays": 30, "scratchArchiveAfterDays": 3, "scratchDeleteAfterDays": 7, "callDeleteAfterDays": 30, "worktreeStart": "remote", "idleCloseMinutes": 10, "newSession": ["agent": "", "model": "", "effort": "", "access": [String: String](), "workIn": "baseFolder"] as [String: Any]]
        self.settings = builtIn.merging(settings) { $1 }
        var advertised = offers
        if advertised["steer"] == nil { advertised["steer"] = true }
        let body = (try? JSONSerialization.data(withJSONObject: advertised, options: .sortedKeys)) ?? Data()
        self.offers = advertised.merging(["rev": SHA256.hash(data: body).prefix(8).map { String(format: "%02x", $0) }.joined()]) { _, rev in rev }
        self.helloDelay = helloDelay
        self.protocolVersion = protocolVersion
        let options = NWProtocolWebSocket.Options()
        options.autoReplyPing = true
        let parameters = NWParameters.tcp
        parameters.defaultProtocolStack.applicationProtocols.insert(options, at: 0)
        parameters.requiredInterfaceType = .loopback
        listener = try NWListener(using: parameters, on: .any)
        listener.newConnectionHandler = { [self] connection in
            guard lock.withLock({ if stopped == false { connections.append(connection) }; return stopped == false }) else { return connection.cancel() }
            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + helloDelay) { [self] in
                say(connection, #"{"event":"hello","protocol":\#(protocolVersion),"version":"fixture"}"#)
                receive(connection)
            }
        }
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success else { throw ControlError.timeout }
    }

    /// Fleet stops there, and the host goes on answering.
    func stopEngine() { gate?.stopEngine() }

    func placeGate(token: String?, serverId: String, version: String = "fixture", engine: FixtureEngine? = nil) throws {
        gate = try FixtureGate(behind: listener.port?.rawValue ?? 0, engine: engine, token: token, protocolVersion: protocolVersion, serverId: serverId, version: version)
    }

    func stop() {
        let open = lock.withLock { () -> [NWConnection] in
            stopped = true
            return connections
        }
        gate?.stop()
        listener.cancel()
        open.forEach { $0.cancel() }
        try? FileManager.default.removeItem(atPath: pending)
    }

    private var agentList: [[String: Any]] { offers["agents"] as? [[String: Any]] ?? [] }

    private func newSessionReply(_ command: String, id: Int, request: [String: Any]) -> String {
        let suggested = lock.withLock { () -> Int in defer { suggestions += 1 }; return suggestions }
        return FixtureNewSession.reply(command, id: id, request: request, book: book, agents: agentList, suggested: suggested)
    }

    /// `open`: the session of the plan joins the list at once, working with its first message, and the clients that follow the list are told it changed.
    private func openSession(_ connection: NWConnection, id: Int, plan: [String: Any]?) {
        let opened = FixtureNewSession.session(for: plan ?? [:], book: book, agents: agentList, id: id)
        guard var session = opened.session else { return say(connection, opened.refusal) }
        session["fixtureReferences"] = plan?["references"]
        let (rev, told) = lock.withLock { () -> (Int, [NWConnection]) in sessions.insert(session, at: 0); revision += 1; return (revision, listeners) }
        say(connection, FixtureNewSession.line(id, ["session": session, "options": [Any]()]))
        for listener in told { say(listener, #"{"event":"changed","topic":"sessions","rev":\#(rev)}"#) }
    }

    private func setDraft(_ draft: [String: Any]?, of id: String?) {
        changed {
            guard let at = sessions.firstIndex(where: { $0["id"] as? String == id }), draft != nil || sessions[at]["draft"] != nil else { return false }
            sessions[at]["draft"] = draft
            return true
        }
    }

    private func say(_ connection: NWConnection, _ text: String) {
        let metadata = NWProtocolWebSocket.Metadata(opcode: .text)
        let context = NWConnection.ContentContext(identifier: "text", metadata: [metadata])
        connection.send(content: Data(text.utf8), contentContext: context, isComplete: true, completion: .contentProcessed { _ in })
    }

    private func receive(_ connection: NWConnection) {
        connection.receiveMessage { [self] data, _, _, error in
            guard error == nil, let data else { return }
            if let request = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let id = request["id"] as? Int, let command = request["cmd"] as? String {
                switch command {
                case "list":
                    let archived = request["archived"] as? Bool ?? false
                    let (rows, unsent) = lock.withLock { (FixtureSessionsList.listed(sessions, archived: archived), archived ? [] : drafts) }
                    let body = (try? JSONSerialization.data(withJSONObject: ["sessions": rows, "newDrafts": unsent], options: .sortedKeys)).map { String(decoding: $0, as: UTF8.self) } ?? #"{"sessions":[]}"#
                    say(connection, #"{"id":\#(id),"ok":true,"data":\#(body)}"#)
                case "subscribe":
                    // it answers what the connection asked to be told about, and says the list changed when a mark does (the person's marks, archives, renames and deletes are what changes here)
                    if request["sessions"] as? Bool == true { lock.withLock { if listeners.contains(where: { $0 === connection }) == false { listeners.append(connection) } } }
                    let projects = request["projects"] as? Bool == true, engineConfig = request["engineConfig"] as? Bool == true
                    // the sessions it follows are the ones it names, and it is answered where each one's conversation is
                    let followed = Set(request["sessionIds"] as? [String] ?? [])
                    lock.withLock { followers.removeAll { $0.connection === connection }; if followed.isEmpty == false { followers.append((connection, followed)) } }
                    let cursors = followed.filter { session(id: $0) != nil }.map { "\"\($0)\":\(chats.cursor(of: $0))" }.joined(separator: ",")
                    say(connection, #"{"id":\#(id),"ok":true,"data":{"rev":1,"cursors":{\#(cursors)}\#(projects ? ",\"projectsRev\":\"fixture\"" : "")\#(engineConfig ? ",\"engineConfigRev\":\"fixture\"" : "")}}"#)
                case "pin", "snooze", "seen", "archive", "rename", "delete":
                    // the host keeps what the person does to a session as the real one does; one that works or waits is not archived or deleted, which it says in words
                    enum Outcome { case unknown, busy, invalid, done }
                    let outcome: Outcome = lock.withLock {
                        guard let session = request["sessionId"] as? String, let at = sessions.firstIndex(where: { $0["id"] as? String == session }) else { return .unknown }
                        let busy = ["working", "waiting_approval"].contains(sessions[at]["state"] as? String)
                        switch command {
                        case "archive":
                            guard let archived = request["archived"] as? Bool else { return .invalid }
                            if archived && busy { return .busy }
                            sessions[at]["archived"] = archived
                        case "rename":
                            guard let title = request["title"] as? String else { return .invalid }
                            sessions[at]["title"] = title
                        case "delete":
                            if busy { return .busy }
                            sessions.remove(at: at)
                        default:
                            guard FixtureServer.mark(&sessions[at], by: request) else { return .invalid }
                        }
                        return .done
                    }
                    switch outcome {
                    case .unknown: say(connection, #"{"id":\#(id),"ok":false,"error":"unknown session","code":"session.unknown","params":{}}"#)
                    case .busy: say(connection, #"{"id":\#(id),"ok":false,"error":"Stop the session first","code":"session.busy","params":{}}"#)
                    case .invalid: say(connection, #"{"id":\#(id),"ok":false,"error":"invalid request","code":"request.invalid","params":{}}"#)
                    case .done:
                        say(connection, #"{"id":\#(id),"ok":true,"data":{}}"#)
                        let (rev, told) = lock.withLock { () -> (Int, [NWConnection]) in revision += 1; return (revision, listeners) }
                        for listener in told { say(listener, #"{"event":"changed","topic":"sessions","rev":\#(rev)}"#) }
                    }
                case "deletePreview":
                    let ids = (request["sessionIds"] as? [String] ?? []).map { #"{"sessionId":"\#($0)","worktree":null}"# }.joined(separator: ",")
                    say(connection, #"{"id":\#(id),"ok":true,"data":{"sessions":[\#(ids)]}}"#)
                case "allowedHosts", "allowHost", "removeAllowedHost":
                    guard let reply = lock.withLock({ FixtureServer.allowedHosts(request, in: &allowedHosts, cannotReach: book["cannotReach"] as? [String] ?? []) }) else { break }
                    say(connection, reply.refusal.map { FixtureNewSession.refused(id, $0.code, $0.text) } ?? FixtureNewSession.line(id, ["hosts": reply.hosts]))
                case "offers":
                    let body = (try? JSONSerialization.data(withJSONObject: offers, options: .sortedKeys)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
                    say(connection, #"{"id":\#(id),"ok":true,"data":\#(body)}"#)
                case "harnessModels":
                    let harness = request["harness"] as? String ?? ""
                    if let models = harnessModels[harness] {
                        let body = (try? JSONSerialization.data(withJSONObject: ["harness": harness, "models": models], options: .sortedKeys)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
                        say(connection, #"{"id":\#(id),"ok":true,"data":\#(body)}"#)
                    } else {
                        say(connection, #"{"id":\#(id),"ok":false,"error":"No account of \#(harness) on this host has its program","code":"models.noAccount","params":{"harness":"\#(harness)"}}"#)
                    }
                case "getSessionsSettings":
                    let body = (try? JSONSerialization.data(withJSONObject: ["settings": settings], options: .sortedKeys)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
                    say(connection, #"{"id":\#(id),"ok":true,"data":\#(body)}"#)
                case "usage":
                    let body = (try? JSONSerialization.data(withJSONObject: usage, options: .sortedKeys)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
                    say(connection, #"{"id":\#(id),"ok":true,"data":\#(body)}"#)
                case "hostInfo" where serverId != nil:
                    let home = book["home"] as? String ?? "/Users/demo"
                    say(connection, #"{"id":\#(id),"ok":true,"data":{"home":"\#(home)","projectsFolder":"\#(home)/projects","carrierFolder":"\#(home)/.carrier","hostname":"\#(name)","serverId":"\#(serverId ?? "")"}}"#)
                case "agents", "agentOptions", "listProjects", "listDirectory", "workspace", "fetch", "suggestName", "checkName":
                    say(connection, newSessionReply(command, id: id, request: request))
                case _ where FixtureProjectPages.commands.contains(command):
                    say(connection, projectPages.reply(command, id: id, request: request) ?? FixtureNewSession.refused(id, "request.invalid", "invalid request"))
                case "open":
                    openSession(connection, id: id, plan: request["plan"] as? [String: Any])
                case "saveNewDraft":
                    var saved: [String: Any]?
                    changed { saved = FixtureDrafts.save(request, in: &drafts); return saved != nil }
                    say(connection, saved.map { FixtureNewSession.line(id, ["draft": $0]) } ?? FixtureNewSession.refused(id, "request.invalid", "invalid request"))
                case "deleteNewDraft":
                    changed { drafts.removeAll { $0["id"] as? String == request["draftId"] as? String }; return true }
                    say(connection, FixtureNewSession.line(id, [String: Any]()))
                case "setDraft":
                    setDraft(request["draft"] as? [String: Any], of: request["sessionId"] as? String)
                    say(connection, FixtureNewSession.line(id, [String: Any]()))
                case "events", "send", "interrupt", "answer", "setOption", "switchAgent", "retryPreparation", "cancelPreparation", "stopTask", "endedWork", "clearWork", "sessionPage":
                    // as the real host: what is sent takes the draft with it
                    if command == "send" { setDraft(nil, of: request["sessionId"] as? String) }
                    say(connection, chats.reply(command, id: id, request: request) ?? #"{"id":\#(id),"ok":false,"error":"invalid request","code":"request.invalid","params":{}}"#)
                case "settings", "change", "sample":
                    say(connection, lock.withLock { calls.reply(command, id: id, request: request) })
                case "beginAttachment", "putAttachmentChunk", "finishAttachment", "discardAttachment":
                    say(connection, uploads.reply(id, request, pending: pending).map { String(decoding: $0, as: UTF8.self) } ?? FixtureNewSession.refused(id, "request.invalid", "invalid request"))
                default:
                    say(connection, #"{"id":\#(id),"ok":false,"error":"This fixture host only lists sessions","code":"fixture.unsupported","params":{}}"#)
                }
            }
            receive(connection)
        }
    }
}
