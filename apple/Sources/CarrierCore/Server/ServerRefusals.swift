import Foundation

/// What the app says when a server's remote connection refuses it, as the server's status codes say it (docs/cli.md, "Server remote connection"). Codes of the app's own start with `app.`.
extension Refusal {
    static let serverUnauthorized = Refusal(code: "app.server.unauthorized", text: "The server did not accept this Mac. Check the token in the server's settings, or sign in to the same Tailscale account as the server.")
    static let serverBlocked = Refusal(code: "app.server.blocked", text: "This server blocked this device.")
    static let serverHasNoService = Refusal(code: "app.server.noService", text: "The server has no such service. It may be older than this app.")
    static let serverServiceDown = Refusal(code: "app.server.serviceDown", text: "The server is up but that service is not running on it.")
    /// It passes: whoever retries a closed connection retries this one.
    static let serverUnanswered = Refusal(code: "app.server.unanswered", text: "The server could not check with Tailscale that this device is yours. Try again in a moment.")
}
