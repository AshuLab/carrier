import Foundation

/// The server code: what a server shows as a QR (`carrier server status`, Settings › Server) and a phone scans to add it. A link, `carrier://server?url=ws://<host>:<port>&id=<serverId>[&token=<token>]`,
/// whose values are percent-encoded (`:` and `/` stay as they are). Its form is the contract fixture `server-code.json`, written by `server-status.test.ts` and parsed in `ServerCodeTests`.
/// The token is there only when the person asked for it when the code was shown; a server that answers 401 to a code without it is asked for it in the app.
public struct ServerCode: Equatable, Sendable {
    /// The address as `serverURL` takes it: `ws://<host>:<port>`.
    public let url: String
    /// The server's own id, which tells the same server reached at another address.
    public let id: String
    public let token: String?

    public init(url: String, id: String, token: String? = nil) { (self.url, self.id, self.token) = (url, id, token) }

    /// What a scan reads; nil when it is not a Carrier server code: another scheme or host, no `url` (a WebSocket one) or no `id`.
    public init?(link: String) {
        let text = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count <= 2000, let parts = URLComponents(string: text), parts.scheme == "carrier", parts.host == "server" else { return nil }
        let values = Dictionary(parts.queryItems?.compactMap { item in item.value.map { (item.name, $0) } } ?? [], uniquingKeysWith: { first, _ in first })
        guard let url = values["url"], url.hasPrefix("ws://") || url.hasPrefix("wss://"), let id = values["id"], id.isEmpty == false else { return nil }
        self.init(url: url, id: id, token: values["token"].flatMap { $0.isEmpty ? nil : $0 })
    }

    /// The link the QR carries.
    public var link: String {
        "carrier://server?url=\(Self.encoded(url))&id=\(Self.encoded(id))" + (token.map { "&token=\(Self.encoded($0))" } ?? "")
    }

    // the characters `encodeURIComponent` leaves, and `:` and `/`, which a query allows and keep the address readable
    private static let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'():/")
    private static func encoded(_ value: String) -> String { value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value }
}
