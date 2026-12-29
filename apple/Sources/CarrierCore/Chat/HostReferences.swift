import Foundation
import Observation

// Another host in a message (docs/adr/server/0125): who the `@` list offers, and what naming one asks of the person before the message goes.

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

/// What a box holds when the person sends: read before a host it names is tried, and again after.
public struct BoxMessage: Equatable, Sendable {
    public let text: String
    /// Those the text names (`sentReferences`).
    public let references: [MessageReference]
    /// The ids of the files on the box.
    public let files: [String]
    /// Whether the box may send it.
    public let ready: Bool
    /// The passage the message replies to.
    public let quote: String?

    public init(text: String, references: [MessageReference], files: [String] = [], ready: Bool = true, quote: String? = nil) {
        (self.text, self.references, self.files, self.ready, self.quote) = (text, references, files, ready, quote)
    }
}

// The iPhone's boxes keep what they hold in the model; the Mac's makes its own from the view.
extension ConversationModel {
    public var boxMessage: BoxMessage {
        BoxMessage(text: draft, references: sentReferences(in: draft, picked: picked), files: files.map(\.id), ready: loaded && canSendDraft && takesMessages && archived == false, quote: quote)
    }
}

extension NewSessionModel {
    public var boxMessage: BoxMessage {
        BoxMessage(text: text, references: sentReferences(in: text, picked: pickedReferences), files: files.map(\.id), ready: canSendBox, quote: quote)
    }
}

/// Asks the person before a message names a host the session's server may not use, and gives that server what it needs on a yes.
/// One for each window: the question is drawn in the window of the box that asked, and in no other.
@MainActor @Observable public final class HostPermissions {
    public struct Question: Equatable, Sendable {
        public let server: String
        public let host: String
    }

    public enum Answer: Sendable { case allow, decline, cancel }

    /// The hosts of one message that the server could not be given.
    public struct Failure: Equatable, Sendable {
        public struct Missed: Equatable, Sendable {
            public let host: String
            public let reason: Refusal
        }

        public let server: String
        public let missed: [Missed]

        public var hosts: String { missed.map(\.host).formatted(.list(type: .and)) }
        /// Why, with each host's name before its reason when there are several.
        public var words: String {
            missed.count == 1 ? missed[0].reason.shown() : missed.map { "\($0.host): \($0.reason.shown())" }.joined(separator: "\n")
        }
    }

    /// What is being asked now; `answer` settles it.
    public private(set) var question: Question?
    /// Why the server could not be given a host; the screen clears it once told.
    public var failure: Failure?
    @ObservationIgnored private var waiting: CheckedContinuation<Answer, Never>?
    @ObservationIgnored private var asks = 0
    @ObservationIgnored private var closes = 0
    @ObservationIgnored private let connections: HostConnections?

    public init(connections: HostConnections? = nil) { self.connections = connections }

    public func answer(_ answer: Answer) {
        question = nil
        waiting?.resume(returning: answer)
        waiting = nil
    }

    /// The window went: what is asked is settled as Cancel, and a box still trying a host sends nothing.
    public func close() {
        closes += 1
        answer(.cancel)
    }

    /// To call before a box of the host `session` sends a message that names a host: true when the box is to send it now.
    /// False leaves the box as it is: the person closed the question or the window, or by the time the hosts had answered it held something else or was gone (the task is cancelled).
    /// `dropHosts` is called for a server that takes no allowed hosts, which would refuse their references.
    public func clear(on session: String, box: () -> BoxMessage, dropHosts: () -> Void) async -> Bool {
        let asked = box()
        let opened = closes
        let going = await give(asked.references.filter { $0.kind == .host }, to: session, opened: opened)
        guard going != .keep, closes == opened, Task.isCancelled == false, asked.ready, box() == asked else { return false }
        if going == .sendWithoutHosts { dropHosts() }
        return true
    }

    private enum Going { case keep, send, sendWithoutHosts }

    /// A host that is already allowed is given the app's token again, which may have been renewed since.
    private func give(_ named: [MessageReference], to session: String, opened: Int) async -> Going {
        let connections = connections ?? .shared
        guard named.isEmpty == false, let server = connections.connection(for: session) else { return .send }
        let allowed: [AllowedHost]
        do {
            guard let listed = try await server.client.allowedHosts() else { return .sendWithoutHosts }
            allowed = listed
        } catch {
            // the send says what is wrong with a server that does not answer
            return .send
        }
        var missed: [Failure.Missed] = []
        defer { if missed.isEmpty == false, closes == opened { failure = Failure(server: server.name, missed: missed) } }
        for reference in named {
            guard let linked = connections.shown.first(where: { $0.id != session && HostChoice($0).serverId == reference.serverId }),
                  case .remote(let record) = linked.choice, case .webSocket(_, let token) = linked.client.address(), let serverId = reference.serverId
            else { continue }
            let address = record.url.absoluteString
            let kept = allowed.first { $0.serverId == serverId }
            if let kept {
                if token.isEmpty, kept.address == address { continue }
            } else {
                guard closes == opened, Task.isCancelled == false else { return .keep }
                switch await ask(Question(server: server.name, host: linked.name)) {
                case .cancel: return .keep
                case .decline: continue
                case .allow: break
                }
            }
            do {
                _ = try await server.client.allowHost(name: linked.name, address: address, serverId: serverId, token: token.isEmpty ? nil : token)
            } catch {
                let reason = ConversationModel.refusal(error)
                // a host allowed before is still allowed: only a token the person can renew is worth telling then
                if Task.isCancelled == false, kept == nil || reason.has("host.token") { missed.append(.init(host: linked.name, reason: reason)) }
            }
        }
        return .send
    }

    private func ask(_ asked: Question) async -> Answer {
        // one question at a time: an older one still up is settled, and its message stays in its box
        answer(.cancel)
        asks += 1
        let mine = asks
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                waiting = continuation
                question = asked
            }
        } onCancel: {
            Task { @MainActor [weak self] in if self?.asks == mine { self?.answer(.cancel) } }
        }
    }
}
