import Foundation

// Server-owned session drafts and New session drafts (ADR 0110).
extension SessionsClient {
    public func setDraft(_ id: String, draft: SessionDraftRecord?) async throws {
        let encodedDraft: String
        if let draft {
            let data = try JSONEncoder().encode(draft)
            encodedDraft = String(decoding: data, as: UTF8.self)
        } else {
            encodedDraft = "null"
        }
        let fields = ",\"sessionId\":\"\(try wireId(id))\",\"draft\":\(encodedDraft)"
        let target = address()
        let _: AnyReply = try await sessionsRequest(target, "setDraft", fields: fields)
    }

    public func saveNewDraft(
        id: String?, text: String, files: [DraftAttachmentRecord], references: [DraftReferenceRecord],
        plan: NewSessionDraftPlanRecord, updatedAt: Int?
    ) async throws -> NewSessionDraftRecord? {
        let encoder = JSONEncoder()
        var parts: [String] = []
        if let id { parts.append("\"draftId\":\"\(try wireId(id))\"") }
        parts.append("\"text\":\(String(decoding: try encoder.encode(text), as: UTF8.self))")
        if files.isEmpty == false {
            parts.append("\"files\":\(String(decoding: try encoder.encode(files), as: UTF8.self))")
        }
        if references.isEmpty == false {
            parts.append("\"references\":\(String(decoding: try encoder.encode(references), as: UTF8.self))")
        }
        parts.append("\"plan\":\(String(decoding: try encoder.encode(plan), as: UTF8.self))")
        if let updatedAt { parts.append("\"updatedAt\":\(max(0, updatedAt))") }
        let fields = "," + parts.joined(separator: ",")
        let target = address()
        let reply: NewSessionDraftReply = try await sessionsRequest(target, "saveNewDraft", fields: fields)
        return reply.draft
    }

    public func deleteNewDraft(_ id: String) async throws {
        let fields = ",\"draftId\":\"\(try wireId(id))\""
        let target = address()
        let _: AnyReply = try await sessionsRequest(target, "deleteNewDraft", fields: fields)
    }
}
