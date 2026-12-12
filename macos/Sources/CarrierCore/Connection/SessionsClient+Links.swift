import Foundation

extension SessionsClient {
    /// The host looks at each name on its disk, so the wait is the one of the other explorer reads.
    public func sessionLinks(_ id: String, names: [String]) async throws -> [SessionLink] {
        // the host's own limits (src/sessions/server.ts): 1 to 200 names of at most 4096 characters
        let asked = names.filter { $0.utf16.count <= 4096 && $0.contains("\0") == false }.prefix(SessionLink.most)
        if asked.isEmpty { return [] }
        let list = "[" + asked.map(jsonString).joined(separator: ",") + "]"
        let reply: SessionLinksReply = try await link.read("sessionLinks", fields: ",\"sessionId\":\(jsonString(id)),\"names\":\(list)", timeout: 10)
        return reply.links
    }
}
