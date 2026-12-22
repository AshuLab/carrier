import Foundation

extension SessionsClient {
    public func interrupt(_ id: String) async throws { try await interrupt(id, extra: "") }

    public func interruptTurn(_ id: String) async throws {
        let keeps = await link.offers?.keepsBackground
        if keeps != false {
            do { return try await interrupt(id, extra: ",\"keepBackground\":true") } catch ControlError.remote where keeps == nil {}
        }
        try await interrupt(id)
    }

    private func interrupt(_ id: String, extra: String) async throws {
        let fields = ",\"sessionId\":\"\(try wireId(id))\"" + extra
        let target = address()
        let _: AnyReply = try await sessionsRequest(target, "interrupt", fields: fields)
    }
}
