import CryptoKit
import Foundation
import Network
@testable import CarrierCore

/// What a remote host did when the app opened its sessions service: it served it (saying `version`) or the gateway in front of it refused with an HTTP status
/// (401 for a token it did not accept, 503 for a sessions service that is not running).
enum RemoteHostAnswer {
    case serving(version: String)
    case status(Int)
    /// The 503 of a server whose Tailscale did not say whose device this is, which says so in a header.
    case unanswered
    /// The 403 of a device the person blocked there, which says so in a header.
    case blocked
}

/// A remote host on loopback for the tests of the host connections: a WebSocket that says hello and answers `list` with the sessions the test sets, or a plain TCP port that answers every
/// request with an HTTP status, as `carrier server`'s gateway does when it refuses. It counts what it was asked.
final class RemoteHostServer: @unchecked Sendable {
    private let listener: NWListener
    private let uploads = FixtureUploads()
    private var uploadDelay: TimeInterval = 0
    private var dropsAtChunk: Int?
    private var beginsOddly = false
    /// Where the files uploaded to it are (`<id>/<name>`, or `<id>.part/<name>` while one is not whole); `stop` removes it.
    let pending = FileManager.default.temporaryDirectory.appendingPathComponent("remote-host-\(UUID().uuidString)").path
    private let queue = DispatchQueue(label: "remote-host-test-server")
    private let lock = NSLock()
    private var connections: [NWConnection] = []
    /// Set by `stop` before anything is closed: a connection that comes after it is closed at once, so a host that stopped is not served again by the reconnect of the one that was just closed.
    private var stopped = false
    private var activeIds: [String] = []
    private var ended = 0
    /// The state each listed session is in on the wire (`working`, `waiting_approval`), `idle` for one with none; and whether `list` is refused, as a host that fails when asked.
    private var states: [String: String] = [:]
    private var listFails = false
    private var asked: [String: Int] = [:]
    private var askers: Set<ObjectIdentifier> = []
    private var subscriptions: [ObjectIdentifier: (sessions: Bool, ids: [String])] = [:]
    private var revision = 1
    private var received: [(cmd: String, ids: [String])] = []
    /// The models its Antigravity CLI lists, as the JSON of the `models` member, and whether the CLI fails.
    private var models = "[]"
    private var modelsFail = false
    /// What the host says it offers, as the JSON of `agents` and `accounts`, and who listens for a change of it.
    private var offered = #""agents":[],"accounts":[]"#
    private var offerListeners: Set<ObjectIdentifier> = []
    /// What `usage` answers, as the JSON of its quotas.
    private var usageQuotas = "[]"
    /// Its allowed hosts, as the JSON array of `allowedHosts`, the code `allowHost` is refused with, and each `allowHost` it was asked.
    private var allowed = "[]"
    private var allowRefusal: String?
    private var allows: [[String: String]] = []
    /// The id of its server that `hostInfo` says; nil is a host that never ran `carrier server`.
    private var serverId: String?
    /// The protocol its hello says to each connection that opens from now on.
    private var speaks: Int
    var port: UInt16 { listener.port?.rawValue ?? 0 }
    var url: String { "ws://127.0.0.1:\(port)" }

    /// `subscribe` is answered (what each connection subscribed to is kept) and `notifySessions` pushes; `events` answers a session with nothing yet. Any other request is answered with an empty reply, and `deletePreview` with no previews;
    /// `requests` says what was asked of the session ids. `offers` is answered with what `setOffers` was given, its revision a digest of it; `subscribe` with `offers` is kept and `notifyOffers` pushes.
    init(_ answer: RemoteHostAnswer, sessions: [String] = [], protocolVersion: Int = 3) throws {
        activeIds = sessions
        speaks = protocolVersion
        let parameters: NWParameters
        switch answer {
        case .serving:
            let options = NWProtocolWebSocket.Options()
            options.autoReplyPing = true
            parameters = NWParameters.tcp
            parameters.defaultProtocolStack.applicationProtocols.insert(options, at: 0)
        case .status, .unanswered, .blocked:
            parameters = NWParameters.tcp
        }
        parameters.requiredInterfaceType = .loopback
        listener = try NWListener(using: parameters, on: .any)
        listener.newConnectionHandler = { [self] connection in
            guard lock.withLock({ if stopped == false { connections.append(connection) }; return stopped == false }) else { return connection.cancel() }
            connection.start(queue: queue)
            switch answer {
            case .serving(let version):
                say(connection, #"{"event":"hello","protocol":\#(lock.withLock { speaks }),"version":"\#(version)"}"#)
                receive(connection)
            case .status, .unanswered, .blocked:
                let status = switch answer {
                case .status(let code): "\(code) Refused"
                case .unanswered: "503 Service Unavailable\r\nX-Carrier-Refusal: unanswered"
                default: "403 Forbidden\r\nX-Carrier-Refusal: blocked"
                }
                connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { _, _, _, _ in
                    let head = "HTTP/1.1 \(status)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                    connection.send(content: Data(head.utf8), completion: .contentProcessed { _ in connection.cancel() })
                }
            }
        }
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success else { throw ControlError.timeout }
    }

    /// Each request of an upload is answered `delay` later, and the connection of the chunk number `drop` (counted from 1, over every upload) ends with no answer.
    func setUploads(delay: TimeInterval = 0, dropAtChunk drop: Int? = nil) { lock.withLock { (uploadDelay, dropsAtChunk) = (delay, drop) } }

    /// `beginAttachment` is answered with something the app does not understand, or as it should.
    func beginUploadsOddly(_ odd: Bool) { lock.withLock { beginsOddly = odd } }

    /// The protocol the hello says from the next connection on: a server that was updated.
    func set(protocolVersion: Int) { lock.withLock { speaks = protocolVersion } }

    func set(sessions: [String]) {
        lock.withLock { activeIds = sessions }
        notifySessions()
    }

    /// The sessions listed from now on (a change of the list says so to who subscribed), each in its state (`working`, `waiting_approval`, `idle`), and whether `list` fails: the app reads that as a host that does not answer.
    func set(sessions: [String: String], listFails: Bool = false) {
        lock.withLock {
            activeIds = sessions.keys.sorted()
            states = sessions
            self.listFails = listFails
        }
        notifySessions()
    }

    /// `list` fails from now on (`true`) or answers again (`false`), the sessions it holds unchanged.
    func failList(_ fails: Bool) {
        lock.withLock { listFails = fails }
        notifySessions()
    }

    /// What the host offers from now on: the JSON of the `agents` and `accounts` members of the reply. Its revision is a digest of it, so the same words are the same revision.
    func setOffers(agents: String, accounts: String) { lock.withLock { offered = #""agents":\#(agents),"accounts":\#(accounts)"# } }
    /// It takes the requests of allowed hosts from now on, holding `hosts` and refusing `allowHost` with `refusal`.
    func setAllowed(_ hosts: String = "[]", refusal: String? = nil) {
        lock.withLock {
            (allowed, allowRefusal) = (hosts, refusal)
            offered = #""agents":[],"accounts":[],"allowedHosts":true"#
        }
    }
    /// The `allowHost` requests, in order, without their `cmd` and `id`.
    var allowRequests: [[String: String]] { lock.withLock { allows } }
    /// The server ids it has in `allowedHosts`.
    var allowedIds: [String] { lock.withLock { Self.entries(allowed).compactMap { $0["serverId"] as? String } } }
    private static func entries(_ json: String) -> [[String: Any]] { (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [[String: Any]] ?? [] }
    /// The id `hostInfo` says from now on (nil: none); the app reads it when it connects, or when it looks at the host again.
    func set(serverId: String?) { lock.withLock { self.serverId = serverId } }
    /// What `usage` answers from now on: the JSON array of its accounts' quotas.
    func setUsage(quotas: String) { lock.withLock { usageQuotas = quotas } }
    /// What the host's Antigravity CLI lists from now on, as the JSON array of `{id, label}`; `fail` is a CLI that fails (`models.failed`).
    func setModels(_ json: String, fail: Bool = false) { lock.withLock { (models, modelsFail) = (json, fail) } }
    /// The revision of what is offered now.
    var offersRev: String { lock.withLock { digest(offered) } }
    private func digest(_ text: String) -> String { SHA256.hash(data: Data(text.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined() }
    /// How many connections listen for a change of the offers.
    var offerListening: Int { lock.withLock { offerListeners.count } }

    /// The offers changed: a notice to each connection that subscribed to them.
    func notifyOffers() {
        let (rev, targets) = lock.withLock { () -> (String, [NWConnection]) in
            (digest(offered), connections.filter { offerListeners.contains(ObjectIdentifier($0)) })
        }
        targets.forEach { say($0, #"{"event":"changed","topic":"offers","rev":"\#(rev)"}"#) }
    }
    /// What each connection last subscribed to, as `(sessions, ids)`.
    var subscribed: [(sessions: Bool, ids: [String])] { lock.withLock { Array(subscriptions.values) } }

    /// The list changed: a notice to each connection that subscribed to it.
    func notifySessions() {
        let (rev, targets) = lock.withLock { () -> (Int, [NWConnection]) in
            revision += 1
            return (revision, connections.filter { subscriptions[ObjectIdentifier($0)]?.sessions == true })
        }
        targets.forEach { say($0, #"{"event":"changed","topic":"sessions","rev":\#(rev)}"#) }
    }
    /// The requests that named sessions, in order: the command and the session ids it carried.
    var requests: [(cmd: String, ids: [String])] { lock.withLock { received } }
    /// The session ids `command` was asked of.
    func ids(of command: String) -> [String] { lock.withLock { received.filter { $0.cmd == command }.flatMap(\.ids) } }
    func asks(_ command: String) -> Int { lock.withLock { asked[command, default: 0] } }
    /// How many connections it accepted.
    var accepted: Int { lock.withLock { connections.count } }
    /// How many of them the app closed.
    var closed: Int { lock.withLock { ended } }
    /// How many connections have asked something: every request, `hostInfo` that says the server's id included, counts.
    var connectionsAsking: Int { lock.withLock { askers.count } }

    func stop() {
        let open = lock.withLock { () -> [NWConnection] in
            stopped = true
            return connections
        }
        listener.cancel()
        open.forEach { $0.cancel() }
        try? FileManager.default.removeItem(atPath: pending)
    }

    private func say(_ connection: NWConnection, _ text: String) {
        let metadata = NWProtocolWebSocket.Metadata(opcode: .text)
        let context = NWConnection.ContentContext(identifier: "text", metadata: [metadata])
        connection.send(content: Data(text.utf8), contentContext: context, isComplete: true, completion: .contentProcessed { _ in })
    }

    private func receive(_ connection: NWConnection) {
        connection.receiveMessage { [self] data, _, _, error in
            guard error == nil, let data else { return lock.withLock { ended += 1 } }
            if let request = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let id = request["id"] as? Int, let command = request["cmd"] as? String {
                let named = (request["sessionId"] as? String).map { [$0] } ?? request["sessionIds"] as? [String] ?? []
                lock.withLock {
                    asked[command, default: 0] += 1
                    askers.insert(ObjectIdentifier(connection))
                    if named.isEmpty == false, command != "subscribe" { received.append((command, named)) }
                }
                if command == "subscribe" {
                    lock.withLock {
                        subscriptions[ObjectIdentifier(connection)] = (request["sessions"] as? Bool ?? false, request["sessionIds"] as? [String] ?? [])
                        if request["offers"] as? Bool == true { offerListeners.insert(ObjectIdentifier(connection)) } else { offerListeners.remove(ObjectIdentifier(connection)) }
                    }
                    say(connection, ok(id, #"{"rev":1,"cursors":{}}"#))
                    receive(connection)
                    return
                }
                let (delay, drop) = lock.withLock { (uploadDelay, command == "putAttachmentChunk" && asked[command] == dropsAtChunk) }
                if drop { return connection.cancel() }
                if command == "beginAttachment", lock.withLock({ beginsOddly }) {
                    say(connection, ok(id, #"{"attachment":1}"#))
                    receive(connection)
                    return
                }
                if let reply = uploads.reply(id, request, pending: pending) {
                    let text = String(decoding: reply, as: UTF8.self).trimmingCharacters(in: .newlines)
                    queue.asyncAfter(deadline: .now() + delay) { [self] in say(connection, text) }
                    receive(connection)
                    return
                }
                // a request the service is stuck on: it is never answered
                if command == "stall" {
                    receive(connection)
                    return
                }
                if command == "offers" {
                    let (body, rev) = lock.withLock { (offered, digest(offered)) }
                    say(connection, ok(id, #"{"rev":"\#(rev)",\#(body)}"#))
                    receive(connection)
                    return
                }
                if command == "harnessModels" {
                    let (body, fail) = lock.withLock { (models, modelsFail) }
                    say(connection, fail ? #"{"id":\#(id),"ok":false,"error":"The models of agy could not be listed","code":"models.failed","params":{"harness":"agy"}}"# : ok(id, #"{"harness":"agy","models":\#(body)}"#))
                    receive(connection)
                    return
                }
                if command == "allowedHosts" || command == "allowHost" || command == "removeAllowedHost" {
                    let (hosts, refusal) = lock.withLock { () -> (String, String?) in
                        if command == "allowHost" { allows.append(request.compactMapValues { $0 as? String }.filter { $0.key != "cmd" }) }
                        if command == "removeAllowedHost" {
                            let left = Self.entries(allowed).filter { $0["serverId"] as? String != request["serverId"] as? String }
                            allowed = String(decoding: (try? JSONSerialization.data(withJSONObject: left)) ?? Data("[]".utf8), as: UTF8.self)
                        }
                        return (allowed, command == "allowHost" ? allowRefusal : nil)
                    }
                    say(connection, refusal.map { #"{"id":\#(id),"ok":false,"error":"refused","code":"\#($0)","params":{}}"# } ?? ok(id, #"{"hosts":\#(hosts)}"#))
                    receive(connection)
                    return
                }
                if command == "usage" {
                    let quotas = lock.withLock { usageQuotas }
                    say(connection, ok(id, #"{"checkedAt":1,"quotas":\#(quotas),"summary":{}}"#))
                    receive(connection)
                    return
                }
                if command == "hostInfo" {
                    let said = lock.withLock { serverId }.map { #""\#($0)""# } ?? "null"
                    say(connection, ok(id, #"{"home":"/h","projectsFolder":"/h/p","carrierFolder":"/h/.carrier","hostname":"x","serverId":\#(said)}"#))
                    receive(connection)
                    return
                }
                if command == "agents" {
                    say(connection, ok(id, #"[{"name":"claude","harness":"claude","found":true}]"#))
                    receive(connection)
                    return
                }
                if command == "agentOptions" {
                    say(connection, ok(id, #"{"options":[],"commands":[]}"#))
                    receive(connection)
                    return
                }
                if command == "deletePreview" {
                    say(connection, ok(id, #"{"sessions":[]}"#))
                    receive(connection)
                    return
                }
                if command == "events" {
                    say(connection, ok(id, #"{"events":[],"cursor":0,"streaming":{"id":0,"from":0,"text":""},"session":{"state":"idle","live":true,"agent":"claude","archived":false}}"#))
                    receive(connection)
                    return
                }
                if command == "list", lock.withLock({ listFails }) {
                    say(connection, #"{"id":\#(id),"ok":false,"error":"The sessions service failed","code":"list.failed"}"#)
                    receive(connection)
                    return
                }
                let archived = request["archived"] as? Bool ?? false
                let (ids, stateOf) = lock.withLock { (archived ? [] : activeIds, states) }
                let rows = ids.map {
                    #"{"id":"\#($0)","agent":"claude","harness":"claude","folder":"/w","title":"t","state":"\#(stateOf[$0] ?? "idle")","createdAt":1,"lastActiveAt":2,"archived":false,"live":true}"#
                }.joined(separator: ",")
                say(connection, ok(id, #"{"sessions":[\#(rows)]}"#))
            }
            receive(connection)
        }
    }
}
