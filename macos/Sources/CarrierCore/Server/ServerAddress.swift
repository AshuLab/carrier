import Foundation

/// Why a server cannot be added as the person typed it.
public enum ServerProblem: Error, Equatable, Sendable {
    case nameTooLong
    case urlInvalid
    /// A plain `ws://` address that is not loopback, Tailscale's range or a `.ts.net` name: the token would travel in the clear.
    case urlInsecure
    case tokenEmpty
}

/// The address of a server on another machine, as the person typed it (`mac-casa.tail1234.ts.net`, `100.101.102.103:47770`, `wss://host`), made into the URL the app opens.
/// The scheme defaults to `ws://` and the port to `carrier server`'s own (47770); a path, a query or credentials are refused, since the service paths are the app's.
/// A plain `ws://` goes only to a place the network encrypts or never leaves the machine: loopback, Tailscale's addresses (100.64.0.0/10, fd7a:115c:a1e0::/48) and `.ts.net` names.
/// Anything else needs `wss://`: an allowlist, as the server's own `--listen` is.
public func serverURL(_ text: String) -> Result<URL, ServerProblem> {
    var typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard typed.isEmpty == false, typed.count <= 300 else { return .failure(.urlInvalid) }
    if typed.contains("://") == false { typed = "ws://" + typed }
    guard var parts = URLComponents(string: typed), let scheme = parts.scheme?.lowercased(), scheme == "ws" || scheme == "wss",
        let host = parts.host?.lowercased(), host.isEmpty == false,
        parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
        parts.path.isEmpty || parts.path == "/"
    else { return .failure(.urlInvalid) }
    if scheme == "ws", isEncryptedByNetwork(host: host) == false { return .failure(.urlInsecure) }
    parts.scheme = scheme
    parts.host = host
    parts.path = ""
    if parts.port == nil, scheme == "ws" { parts.port = 47770 }
    guard let url = parts.url else { return .failure(.urlInvalid) }
    return .success(url)
}

/// Whether a plain connection to `host` is safe: the machine itself, or inside Tailscale's WireGuard tunnel.
func isEncryptedByNetwork(host: String) -> Bool {
    let name = host.hasPrefix("[") && host.hasSuffix("]") ? String(host.dropFirst().dropLast()) : host
    if name == "localhost" || name == "::1" || name.hasSuffix(".ts.net") { return true }
    if name.hasPrefix("fd7a:115c:a1e0:") { return true }
    let octets = name.split(separator: ".", omittingEmptySubsequences: false).compactMap { UInt8($0) }
    guard octets.count == 4, name.split(separator: ".").count == 4 else { return false }
    return octets[0] == 127 || (octets[0] == 100 && (64...127).contains(octets[1]))
}
