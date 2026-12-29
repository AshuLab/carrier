import Foundation

// The other hosts a server may use for its agents (docs/adr/server/0126). The app gives it an address, a server id and a token, and reads back which it has, never a token.
// Each answers nil for a host whose `offers` do not say it takes these requests: that host is asked none of them. A refusal's code (`host.token`, `host.unreachable`...) says which it was.

/// A host that a server may use, as the server lists it.
public struct AllowedHost: Decodable, Equatable, Identifiable, Sendable {
    public let serverId: String
    public let name: String
    public let address: String
    public let hasToken: Bool
    public var id: String { serverId }

    public init(serverId: String, name: String, address: String, hasToken: Bool) {
        self.serverId = serverId
        self.name = name
        self.address = address
        self.hasToken = hasToken
    }
}

struct AllowedHostsReply: Decodable { let hosts: [AllowedHost] }

extension SessionsClient {
    public func allowedHosts() async throws -> [AllowedHost]? {
        guard try await takesAllowedHosts() else { return nil }
        let reply: AllowedHostsReply = try await link.read("allowedHosts")
        return reply.hosts
    }

    /// The host tries the other one before it keeps it, each step of which has its seconds, so the wait is far longer than the 5 of the other requests.
    public func allowHost(name: String, address: String, serverId: String, token: String?) async throws -> [AllowedHost]? {
        let fields = ",\"name\":\(jsonString(name)),\"address\":\(jsonString(address)),\"serverId\":\(jsonString(serverId))" + (token.map { ",\"token\":" + jsonString($0) } ?? "")
        return try await changeAllowedHosts("allowHost", fields: fields, timeout: 60)
    }

    public func removeAllowedHost(_ serverId: String) async throws -> [AllowedHost]? {
        try await changeAllowedHosts("removeAllowedHost", fields: ",\"serverId\":\(jsonString(serverId))", timeout: 5)
    }

    private func changeAllowedHosts(_ command: String, fields: String, timeout: TimeInterval) async throws -> [AllowedHost]? {
        guard try await takesAllowedHosts() else { return nil }
        let target = address()
        let reply: AllowedHostsReply = try await sessionsRequest(target, command, fields: fields, timeout: timeout)
        return reply.hosts
    }

    /// What the host said last, and when that is no, what it says now: it may have been updated since.
    private func takesAllowedHosts() async throws -> Bool {
        if link.offers?.allowsHosts == true { return true }
        return try await link.readOffers().allowsHosts
    }
}
