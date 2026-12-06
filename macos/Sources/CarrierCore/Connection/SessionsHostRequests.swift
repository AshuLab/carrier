import Foundation

/// Only a UUID goes on the wire as the session id, as the host accepts nothing else.
func wireId(_ id: String) throws -> String {
    guard let id = UUID(uuidString: id)?.uuidString.lowercased() else { throw ControlError.remote(.sessionIdInvalid) }
    return id
}

/// A string as a JSON literal, so quotes, newlines and anything else in it stay inside the string on the wire.
func jsonString(_ text: String) -> String { String(decoding: (try? JSONEncoder().encode(text)) ?? Data("\"\"".utf8), as: UTF8.self) }

/// Makes one request the host said it can answer, on a connection whose hello was read, and decodes its reply.
func sessionsExchange<Reply: Decodable & Sendable>(
    _ connection: ServiceConnection, _ command: String, requires capability: Capability, fields: String = "",
    also: [(capability: Capability, fields: String)] = [], timeout: TimeInterval = 5
) async throws -> Reply {
    let capabilities = await connection.capabilities
    guard capabilities.contains(capability) else { throw ControlError.remote(.hostLacks(command)) }
    // fields only a host that lists their capability understands: an older one is not sent them
    let sent = fields + also.filter { capabilities.contains($0.capability) }.map(\.fields).joined()
    return try await connection.request(command, fields: sent, as: Reply.self, timeout: .seconds(timeout))
}

/// Connects, reads the hello, makes one request the host said it can answer, decodes its reply and closes the connection.
func sessionsRequest<Reply: Decodable & Sendable>(
    _ address: ServiceAddress, _ command: String, requires capability: Capability, fields: String = "", also: [(capability: Capability, fields: String)] = [],
    timeout: TimeInterval = 5
) async throws -> Reply {
    let signpost = Signposts.poll.beginInterval("sessions request", id: Signposts.poll.makeSignpostID(), "\(command, privacy: .public)")
    defer { Signposts.poll.endInterval("sessions request", signpost) }
    let connection = try await ServiceConnection.open(address, timeout: .seconds(timeout))
    do {
        let reply: Reply = try await sessionsExchange(connection, command, requires: capability, fields: fields, also: also, timeout: timeout)
        await connection.close()
        return reply
    } catch {
        await connection.close()
        throw error
    }
}

/// `sessionsRequest`, but a host that does not list the request is told in the words of what to do about it.
func usageRequest<Reply: Decodable & Sendable>(_ address: ServiceAddress, _ command: String, requires capability: Capability, fields: String, timeout: TimeInterval = 5) async throws -> Reply {
    do { return try await sessionsRequest(address, command, requires: capability, fields: fields, timeout: timeout) } catch ControlError.remote(let reason) where reason.isHostLacking(command) {
        throw ControlError.remote(.usageNeedsNewerHost)
    }
}

/// `sessionsRequest` for the `projects` capability (or `capability`, for a request whose reply changed later), but a host that does not list it is told in the words of what to do about it.
func projectsRequest<Reply: Decodable & Sendable>(_ address: ServiceAddress, _ command: String, requires capability: Capability = .projectsV2, fields: String = "", timeout: TimeInterval = 5) async throws -> Reply {
    do { return try await sessionsRequest(address, command, requires: capability, fields: fields, timeout: timeout) } catch ControlError.remote(let reason) where reason.isHostLacking(command) {
        throw ControlError.remote(.projectsNeedNewerHost)
    }
}

/// `sessionsRequest` for the `engineConfig` capability, but a host that does not list it is told in the words of what to do about it.
func engineConfigRequest<Reply: Decodable & Sendable>(_ address: ServiceAddress, _ command: String, fields: String = "", timeout: TimeInterval = 5) async throws -> Reply {
    do { return try await sessionsRequest(address, command, requires: .engineConfig, fields: fields, timeout: timeout) } catch ControlError.remote(let reason) where reason.isHostLacking(command) {
        throw ControlError.remote(.configNeedsNewerHost)
    }
}

public let hostNotRunning = "The sessions service is not running"
