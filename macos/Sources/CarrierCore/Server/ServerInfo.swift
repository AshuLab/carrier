import Foundation

/// The `serverId` that `GET /info` of the server at `url` says, with the token of `address` as the bearer when it has one; nil when it does not say it or does not answer.
/// What tells two hosts that are the same server apart, and what the View sheet shows.
func fetchServerId(of address: ServiceAddress, url: URL) async -> String? {
    guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
    parts.scheme = parts.scheme == "wss" ? "https" : "http"
    parts.path = "/info"
    guard let info = parts.url else { return nil }
    var request = URLRequest(url: info, timeoutInterval: 4)
    if case .webSocket(_, let token) = address, token.isEmpty == false { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
    guard let (data, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
    return (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["serverId"] as? String
}
