import Foundation

/// How to reach one service of a server (docs/adr/server/0069): the service's own Unix socket for the local connection, its WebSocket for the remote one.
/// Which of them a server uses is its configuration, never something found out by trying; the code that makes a request holds an address and does not branch on it.
public enum ServiceAddress: Hashable, Sendable, CustomStringConvertible {
    case unix(path: String)
    /// `url` is the whole address of the service (`ws://host:47770/sessions`); the token is sent as a bearer and never printed.
    case webSocket(url: URL, token: String)

    /// The address of `service` on the server `base` of a remote connection (`ws://host:47770`).
    public static func remote(_ base: URL, token: String, service: ServiceName) -> ServiceAddress {
        .webSocket(url: base.appendingPathComponent(service.rawValue), token: token)
    }

    /// Another service of the same remote server; a socket's path is the service's own and has no sibling.
    func sibling(_ service: ServiceName) -> ServiceAddress {
        guard case .webSocket(let url, let token) = self else { return self }
        return .remote(url.deletingLastPathComponent(), token: token, service: service)
    }

    public var isLocal: Bool {
        if case .unix = self { true } else { false }
    }

    public var description: String {
        switch self {
        case .unix(let path): path
        case .webSocket(let url, _): url.absoluteString
        }
    }

    /// A new, open transport to the service; the Unix one fails at once when nobody listens.
    func transport() throws -> any Transport {
        switch self {
        case .unix(let path): try UnixTransport.connect(path: path)
        case .webSocket(let url, let token): WebSocketTransport(url: url, token: token)
        }
    }
}

extension ServiceConnection {
    /// Opens the connection to the service at `address` and reads its hello. A remote one gets at least 15 seconds for it: TCP, Tailscale's handshake and the server's check of who connects come first.
    public static func open(_ address: ServiceAddress, timeout: Duration = .seconds(5)) async throws -> ServiceConnection {
        try await open(address.transport(), timeout: address.isLocal ? timeout : max(timeout, .seconds(15)))
    }
}
