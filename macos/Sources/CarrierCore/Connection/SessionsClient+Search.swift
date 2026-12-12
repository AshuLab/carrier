import Foundation

extension SessionsClient {
    /// The host walks the whole folder, which in a big tree takes a while, so the wait is longer than the 5 seconds of the other requests.
    public func sessionSearch(_ id: String, query: String) async throws -> SessionSearchReply {
        // the host's own limits (src/sessions/server.ts): 1 to 256 characters, no NUL; words that long or empty find nothing
        guard query.isEmpty == false, query.utf16.count <= SessionSearchReply.longest, query.contains("\0") == false else { return .none }
        return try await link.read("sessionSearch", fields: ",\"sessionId\":\(jsonString(id)),\"query\":\(jsonString(query))", timeout: 15)
    }
}
