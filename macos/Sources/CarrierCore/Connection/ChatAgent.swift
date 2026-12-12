import Foundation

public struct ChatAgent: Decodable, Equatable {
    public let name: String
    public let harness: String
    public let model: String?
    /// Whether the agent's binary was found on the host's machine.
    public let found: Bool
    /// The account of `providers.json` the agent runs on, which has its icon, color and label; nil from a host that does not say (the agent's
    /// name is the account's then, as the host names them when `sessions.json` lists no agents).
    public let account: String?

    public init(name: String, harness: String, model: String? = nil, found: Bool, account: String? = nil) {
        self.name = name
        self.harness = harness
        self.model = model
        self.found = found
        self.account = account
    }
}
