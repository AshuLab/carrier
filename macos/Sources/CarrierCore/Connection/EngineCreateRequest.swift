import Foundation

// The one request that makes `engine.json` (ADR 0088): Fleet's setup asks This Mac's server to create the file from a choice of identity and account per role.
// The host chooses the models and the effort each account starts on, and writes the file with the rest of `carrier init`'s defaults; it refuses when the file is there already.
// Over the socket, or through `carrier config` when This Mac's host does not answer, as every request that writes a config file (ConfigRequests.swift).

/// The GitHub account a role signs what it posts as: the person's own `gh` login, or a bot of the Agent Forge registry.
public enum FleetIdentity: Hashable, Sendable {
    case gh
    case bot(String)

    /// `{ kind: "gh" }` or `{ kind: "forge", agent }`, as the host takes it.
    var wire: [String: Any] {
        switch self {
        case .gh: ["kind": "gh"]
        case .bot(let name): ["kind": "forge", "agent": name]
        }
    }
}

/// The choices of Fleet's setup, as `createEngineConfig` takes them: the most repositories the host takes is `maximumRepos`.
public struct CreateEngineConfig: Equatable, Sendable {
    /// A role: who it signs as and the name of the account of `providers.json` that runs it.
    public struct Role: Equatable, Sendable {
        public var identity: FleetIdentity
        public var provider: String

        public init(identity: FleetIdentity, provider: String) { (self.identity, self.provider) = (identity, provider) }

        var wire: [String: Any] { ["identity": identity.wire, "provider": provider] }
    }

    /// The host's own limit (`src/sessions/engine-config-schemas.ts`).
    public static let maximumRepos = 500

    public var author: Role
    public var reviewer: Role
    /// nil: no Lead reviewer.
    public var leadReviewer: Role?
    /// `owner/name` of each repository to watch; each has to be a project of the host.
    public var repos: [String]

    public init(author: Role, reviewer: Role, leadReviewer: Role? = nil, repos: [String]) {
        (self.author, self.reviewer, self.leadReviewer, self.repos) = (author, reviewer, leadReviewer, repos)
    }

    var command: String { "createEngineConfig" }

    /// The fields after `cmd` (and `id` on the socket), as JSON, keys in order.
    var fields: String {
        var body: [String: Any] = ["author": author.wire, "reviewer": reviewer.wire, "repos": repos]
        body["leadReviewer"] = leadReviewer?.wire
        guard let data = try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys, .withoutEscapingSlashes]) else { return "" }
        return "," + String(decoding: data, as: UTF8.self).dropFirst().dropLast()
    }

    /// The request as `carrier config` reads it: the socket's request without its `id`, one line.
    var request: Data { Data("{\"cmd\":\"\(command)\"\(fields)}\n".utf8) }
}
