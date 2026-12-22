import Foundation

/// What entering a server decided: it is kept (added, or updated when the app already had that server), or why it is not.
public enum ServerEntryResult: Equatable, Sendable {
    case added(ServerRecord)
    /// The app already had this server (the same id, or the same address before it knew an id): its address, name and token are the new ones, and it is not in the list twice.
    case updated(ServerRecord)
    /// 401: the server wants a token, or the one given is not accepted (the caller knows if it gave one).
    case needsToken
    /// 403: this device is blocked on the server; a token does not change it.
    case blocked
    /// Nothing answered, or what answered is not a Carrier server: "Is Tailscale on?".
    case noAnswer
    /// Something answered with an HTTP status that is neither of the above: it is up.
    case unexpectedStatus(Int)
    /// The server speaks a protocol the app does not: nothing is kept and the app does not talk to it.
    case differentVersion(ProtocolMatch, ServerInfo?)
    /// What was typed is not an address the app opens (or not a Carrier link).
    case invalid(ServerProblem)
    /// The server answered, but the Keychain would not keep its token: nothing is kept.
    case notKept
}

/// The server entry of the iPhone's onboarding and Remote Hosts view: from an address the person typed or a server code's link they scanned (and a token, when one was asked), it looks at the server's `/info`
/// and decides, over the registry, whether to add it, update the one the app already has, or what to ask or say. The check is a parameter so a test can bring its own server; the app's is `checkServer`.
public struct ServerEntry: Sendable {
    private let registry: ServerRegistry
    private let check: @Sendable (URL, String) async -> ServerCheck

    public init(registry: ServerRegistry = .shared, check: @escaping @Sendable (URL, String) async -> ServerCheck = { await checkServer($0, token: $1) }) {
        self.registry = registry
        self.check = check
    }

    /// `text` is an address (`studio.tail3f2a.ts.net`) or a server code's link (`carrier://server?url=…&id=…[&token=…]`). A typed `token` wins over the one in a link; `name` and `icon` are the person's choice
    /// (no name is the server's host; no icon keeps the one an updated server has, and is the Carrier mark for a new one).
    public func enter(_ text: String, token: String = "", name: String = "", icon: HostIcon? = nil) async -> ServerEntryResult {
        let code = ServerCode(link: text)
        let typed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let given = typed.isEmpty ? (code?.token ?? "") : typed
        let url: URL
        switch serverURL(code?.url ?? text) {
        case .success(let found): url = found
        case .failure(let problem): return .invalid(problem)
        }
        let known = Self.records(registry)
        let sameAddress = known.first { $0.url == url }
        // a server the app already has and a code with no token: the token kept for it is the one to ask with
        let sent = given.isEmpty ? (sameAddress.map { registry.address(of: $0, for: .sessions) }.flatMap(Self.token) ?? "") : given
        switch await check(url, sent) {
        case .needsToken: return .needsToken
        case .blocked: return .blocked
        case .noAnswer: return .noAnswer
        case .unexpectedStatus(let status): return .unexpectedStatus(status)
        case .differentVersion(let match, let info): return .differentVersion(match, info)
        case .answered(let info):
            do {
                // the id is what the server that answered says of itself, so a token kept for another address never goes to this one: it let the app in with none
                let existing = known.first { $0.serverId == info.serverId } ?? sameAddress
                if let existing, try registry.update(existing, name: name.isEmpty ? existing.name : name, address: url.absoluteString, token: given, icon: icon ?? existing.icon, keepsToken: existing.url == url) != nil {
                    registry.setServerId(info.serverId, for: existing)
                    if let kept = Self.records(registry).first(where: { $0.id == existing.id }) { return .updated(kept) }
                }
                return .added(try registry.add(name: name, address: url.absoluteString, token: given, icon: icon ?? .carrier, serverId: info.serverId))
            } catch let problem as ServerProblem {
                return .invalid(problem)
            } catch {
                return .notKept
            }
        }
    }

    /// The token of a server the app already has (a 401 from a kept server: it was rotated): the same entry with the server's own address, name and icon, so the server is updated, never added twice, and the token is kept in the Keychain only when the server accepts it.
    public func give(token: String, to record: ServerRecord) async -> ServerEntryResult {
        await enter(record.url.absoluteString, token: token, name: record.name, icon: record.icon)
    }

    private static func records(_ registry: ServerRegistry) -> [ServerRecord] {
        registry.choices.compactMap { choice in
            if case .remote(let record) = choice { record } else { nil }
        }
    }

    private static func token(_ address: ServiceAddress) -> String? {
        if case .webSocket(_, let token) = address { token } else { nil }
    }
}
