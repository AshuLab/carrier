import Foundation
import Observation

// Another host in a message (docs/adr/server/0120): who the `@` list offers, and what naming one asks of the person before the message goes.

/// A linked host as the `@` list sees it.
public struct HostChoice: Equatable, Identifiable, Sendable {
    /// The app's own id of the host.
    public let id: String
    public let serverId: String?
    public let name: String
    public let icon: HostIcon
    public let answers: Bool
    /// Whether its sessions service says it takes the requests of allowed hosts; nil while it has not said.
    public let takes: Bool?

    public init(id: String, serverId: String?, name: String, icon: HostIcon = .carrier, answers: Bool = true, takes: Bool? = true) {
        (self.id, self.serverId, self.name, self.icon, self.answers, self.takes) = (id, serverId, name, icon, answers, takes)
    }

    @MainActor init(_ connection: HostConnection) {
        var answers = false
        if case .connected = connection.reach { answers = true }
        var kept: String?
        if case .remote(let record) = connection.choice { kept = record.serverId }
        self.init(id: connection.id, serverId: connection.serverId ?? kept, name: connection.name, icon: connection.icon, answers: answers, takes: connection.offers?.allowsHosts)
    }
}

/// The hosts a box of the host `session` offers: none unless that host takes allowed hosts, as an older one refuses the reference.
/// Not itself, nor This Mac, which the app has no address for that another server can use.
/// One that does not answer is offered, not to be picked, unless it is known to take no allowed hosts.
public func hostChoices(_ hosts: [HostChoice], session: String, query: String) -> [HostChoice] {
    guard let own = hosts.first(where: { $0.id == session }), own.takes == true else { return [] }
    return hosts.filter { host in
        host.id != session && host.id != ServerChoice.thisMacID && host.serverId != nil && host.serverId != own.serverId
            && (host.answers ? host.takes == true : host.takes != false)
            && (query.isEmpty || host.name.localizedCaseInsensitiveContains(query))
    }
}

/// Asks the person before a message names a host the session's server may not use, and gives that server what it needs on a yes.
/// One for the app: the question is drawn once, over whatever box asked.
@MainActor @Observable public final class HostPermissions {
    public static let shared = HostPermissions()

    public struct Question: Equatable, Sendable {
        public let server: String
        public let host: String
    }

    public enum Answer: Sendable { case allow, decline, cancel }

    public struct Failure: Equatable, Sendable {
        public let server: String
        public let host: String
        public let reason: Refusal
    }

    /// What is being asked now; `answer` settles it.
    public private(set) var question: Question?
    /// Why the server could not be given a host; the screen clears it once told.
    public var failure: Failure?
    @ObservationIgnored private var waiting: CheckedContinuation<Answer, Never>?
    @ObservationIgnored private var clearing = false
    @ObservationIgnored private let connections: HostConnections?

    public init(connections: HostConnections? = nil) { self.connections = connections }

    public func answer(_ answer: Answer) {
        question = nil
        waiting?.resume(returning: answer)
        waiting = nil
    }

    /// To call before a box of the host `session` sends `references`: false when the message is to stay in the box (the person closed the question, or one is already being asked).
    /// A host that is already allowed is given the app's token again, which may have been renewed since.
    public func clear(_ references: [MessageReference], on session: String) async -> Bool {
        let named = references.filter { $0.kind == .host }
        guard named.isEmpty == false else { return true }
        guard clearing == false else { return false }
        clearing = true
        defer { clearing = false }
        let connections = connections ?? .shared
        guard let server = connections.connection(for: session) else { return true }
        let allowed: [AllowedHost]
        do {
            // a host that takes none is sent the message as written
            guard let listed = try await server.client.allowedHosts() else { return true }
            allowed = listed
        } catch {
            // the send says what is wrong with a server that does not answer
            return true
        }
        for reference in named {
            guard let linked = connections.shown.first(where: { $0.id != session && HostChoice($0).serverId == reference.serverId }),
                  case .remote(let record) = linked.choice, case .webSocket(_, let token) = linked.client.address(), let serverId = reference.serverId
            else { continue }
            let address = record.url.absoluteString
            let kept = allowed.first { $0.serverId == serverId }
            if let kept {
                if token.isEmpty, kept.address == address { continue }
            } else {
                switch await ask(Question(server: server.name, host: linked.name)) {
                case .cancel: return false
                case .decline: continue
                case .allow: break
                }
            }
            do {
                _ = try await server.client.allowHost(name: linked.name, address: address, serverId: serverId, token: token.isEmpty ? nil : token)
            } catch {
                let reason = ConversationModel.refusal(error)
                // a host allowed before is still allowed: only a token the person can renew is worth telling then
                if kept == nil || reason.has("host.token") { failure = Failure(server: server.name, host: linked.name, reason: reason) }
            }
        }
        return true
    }

    private func ask(_ asked: Question) async -> Answer {
        await withCheckedContinuation { continuation in
            waiting = continuation
            question = asked
        }
    }
}
