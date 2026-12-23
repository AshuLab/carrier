import Foundation

/// What `GET /info` of `carrier server` says of itself.
public struct ServerInfo: Equatable, Sendable {
    public let protocolVersion: Int
    public let serverId: String
    public let version: String
}

/// What a look at a server's `/info` found out, told apart for the screen that adds a server or shows it.
public enum ServerCheck: Equatable, Sendable {
    /// It answered, and speaks a protocol the app speaks.
    case answered(ServerInfo)
    /// It answered 401: it wants a token (or the one sent is wrong, which the caller knows).
    case needsToken
    /// It answered 403 and said why: the person blocked this device there (docs/adr/server/0109). Any other 403 is an `unexpectedStatus`.
    case blocked
    /// Nothing answered, or what answered is not a Carrier server: "Is Tailscale on?".
    case noAnswer
    /// It answered with a protocol the app does not speak: `match` says which side to update. `info` is nil for a server too old to have `/info`.
    case differentVersion(ProtocolMatch, ServerInfo?)
    /// Something answered, but not with its identity or a request for a token: the HTTP status it gave (403 of a proxy, 503, 500…). It is up, so it is not "Is Tailscale on?".
    case unexpectedStatus(Int)
}

/// Reads `GET /info` of the server at `base` (`ws://host:47770`, as `serverURL` makes it) with `token` as a bearer when there is one, and classifies it.
/// A 404 is a server older than `/info`, so below any protocol the app speaks. The token is only sent as a header, never kept or printed.
public func checkServer(_ base: URL, token: String, timeout: TimeInterval = 15) async -> ServerCheck {
    guard var parts = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return .noAnswer }
    parts.scheme = parts.scheme == "wss" ? "https" : "http"
    parts.path = "/info"
    guard let url = parts.url else { return .noAnswer }
    var request = URLRequest(url: url, timeoutInterval: timeout)
    if token.isEmpty == false { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
    // a session of its own, as the WebSocket's: no cookies, no cache, released at the end
    let session = URLSession(configuration: .ephemeral)
    defer { session.finishTasksAndInvalidate() }
    guard let (body, response) = try? await session.data(for: request), let answer = response as? HTTPURLResponse else { return .noAnswer }
    switch answer.statusCode {
    case 200:
        guard let info = ServerInfo(body) else { return .noAnswer }
        let match = protocolMatch(info.protocolVersion)
        return match == .match ? .answered(info) : .differentVersion(match, info)
    case 401: return .needsToken
    case 403 where answer.saysBlocked: return .blocked
    case 404: return .differentVersion(.carrierOlder, nil)
    case 503 where answer.saysUnanswered: return .noAnswer
    default: return .unexpectedStatus(answer.statusCode)
    }
}

extension HTTPURLResponse {
    /// The server's own 403 to a device the person blocked, and not a proxy's in the middle (docs/adr/server/0109).
    var saysBlocked: Bool { value(forHTTPHeaderField: "X-Carrier-Refusal") == "blocked" }
    /// The server's own 503 when Tailscale did not tell it whose device this is: it passes, so it is a failed connection and not a refusal (docs/adr/server/0111).
    var saysUnanswered: Bool { value(forHTTPHeaderField: "X-Carrier-Refusal") == "unanswered" }
}

extension ServerInfo {
    private struct Wire: Decodable {
        let `protocol`: Int
        let serverId: String
        let version: String
    }

    init?(_ body: Data) {
        guard let wire = try? JSONDecoder().decode(Wire.self, from: body) else { return nil }
        self.init(protocolVersion: wire.protocol, serverId: wire.serverId, version: wire.version)
    }
}
