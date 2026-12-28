import Foundation

// What ended in a whole session, and what Clear hid of it (docs/specs/sessions-service.md).

extension SessionsClient {
    public func endedWork(_ id: String) async throws -> EndedWork {
        let target = address()
        return try await sessionsRequest(target, "endedWork", fields: ",\"sessionId\":\"\(try wireId(id))\"")
    }

    public func clearWork(_ id: String, ids: [String]) async throws {
        let fields = ",\"sessionId\":\"\(try wireId(id))\",\"ids\":" + String(decoding: try JSONEncoder().encode(ids), as: UTF8.self)
        let target = address()
        let _: AnyReply = try await sessionsRequest(target, "clearWork", fields: fields)
    }
}
