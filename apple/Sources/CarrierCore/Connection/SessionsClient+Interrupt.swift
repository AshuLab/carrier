import Foundation

extension SessionsClient {
    public func interrupt(_ id: String) async throws { try await interrupt(id, extra: "") }

    public func interruptTurn(_ id: String) async throws {
        if await link.offers?.keepsBackground != false {
            do { return try await interrupt(id, extra: ",\"keepBackground\":true") } catch ControlError.remote(let refusal) where refusal.has("request.invalid") {}
        }
        try await interrupt(id)
    }

    private func interrupt(_ id: String, extra: String) async throws {
        let fields = ",\"sessionId\":\"\(try wireId(id))\"" + extra
        let target = address()
        let _: AnyReply = try await sessionsRequest(target, "interrupt", fields: fields)
    }
}
