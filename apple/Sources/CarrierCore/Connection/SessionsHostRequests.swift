import Foundation

/// Only a UUID goes on the wire as the session id, as the host accepts nothing else.
func wireId(_ id: String) throws -> String {
    guard let id = UUID(uuidString: id)?.uuidString.lowercased() else { throw ControlError.remote(.sessionIdInvalid) }
    return id
}

/// A string as a JSON literal, so quotes, newlines and anything else in it stay inside the string on the wire.
func jsonString(_ text: String) -> String { String(decoding: (try? JSONEncoder().encode(text)) ?? Data("\"\"".utf8), as: UTF8.self) }

/// The references of a message as the host's requests take them: a nil field is left out, as the host's schema is strict.
func referencesJSON(_ references: [MessageReference]) -> String { String(decoding: (try? JSONEncoder().encode(references)) ?? Data("[]".utf8), as: UTF8.self) }

/// Makes one request on a connection whose hello was read, and decodes its reply.
func sessionsExchange<Reply: Decodable & Sendable>(_ connection: ServiceConnection, _ command: String, fields: String = "", timeout: TimeInterval = 5) async throws -> Reply {
    try await connection.request(command, fields: fields, as: Reply.self, timeout: .seconds(timeout))
}

/// Connects, reads the hello, makes one request, decodes its reply and closes the connection.
func sessionsRequest<Reply: Decodable & Sendable>(_ address: ServiceAddress, _ command: String, fields: String = "", timeout: TimeInterval = 5, connect: TimeInterval? = nil) async throws -> Reply {
    let signpost = Signposts.poll.beginInterval("sessions request", id: Signposts.poll.makeSignpostID(), "\(command, privacy: .public)")
    defer { Signposts.poll.endInterval("sessions request", signpost) }
    let connection = try await ServiceConnection.open(address, timeout: .seconds(connect ?? timeout))
    do {
        let reply: Reply = try await sessionsExchange(connection, command, fields: fields, timeout: timeout)
        await connection.close()
        return reply
    } catch {
        await connection.close()
        throw error
    }
}

public let hostNotRunning = "The sessions service is not running"
