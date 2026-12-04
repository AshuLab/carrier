import Foundation

/// What the app says when a server's remote connection refuses it, as the server's status codes say it (docs/cli.md, "Server remote connection"). Codes of the app's own start with `app.`.
extension Refusal {
    static let serverUnauthorized = Refusal(code: "app.server.unauthorized", text: "The server did not accept the token. Check it in the server's settings.")
    static let serverRefusedOrigin = Refusal(code: "app.server.originRefused", text: "The server refused the connection because it came from a browser.")
    static let serverHasNoService = Refusal(code: "app.server.noService", text: "The server has no such service. It may be older than this app.")
    static let serverServiceDown = Refusal(code: "app.server.serviceDown", text: "The server is up but that service is not running on it.")
}
