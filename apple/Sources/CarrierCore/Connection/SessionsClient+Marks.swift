import Foundation

// The person's marks on a session, which the session's server keeps (ADR 0103).
extension SessionsClient {
    public func pin(_ id: String, _ pinned: Bool) async throws {
        let fields = ",\"sessionId\":\"\(try wireId(id))\",\"pinned\":\(pinned)"
        let target = address()
        let _: AnyReply = try await sessionsRequest(target, "pin", fields: fields)
    }

    public func snooze(_ id: String, until: Date?) async throws {
        let fields = ",\"sessionId\":\"\(try wireId(id))\",\"until\":" + (until.map { String($0.epochMilliseconds) } ?? "null")
        let target = address()
        let _: AnyReply = try await sessionsRequest(target, "snooze", fields: fields)
    }

    public func seen(_ id: String, at: Date) async throws {
        let fields = ",\"sessionId\":\"\(try wireId(id))\",\"at\":\(max(0, at.epochMilliseconds))"
        let target = address()
        let _: AnyReply = try await sessionsRequest(target, "seen", fields: fields)
    }
}

extension SessionsClient {
    /// Has the agent of a voice call tell how the turns of other sessions ended, or what they wait for. False when there was nothing left to tell: they went on, or the person stopped them.
    public func tellCall(_ id: String, about: [String]) async throws -> Bool {
        let fields = try ",\"sessionId\":\"\(wireId(id))\",\"about\":[" + about.map { "\"\(try wireId($0))\"" }.joined(separator: ",") + "]"
        let target = address()
        let reply: ToldReply = try await sessionsRequest(target, "tellCall", fields: fields)
        return reply.told
    }
}

extension SessionsClient {
    /// Says how long a voice call lasted, for the log of calls.
    public func endCall(_ id: String, seconds: Int) async throws {
        let fields = ",\"sessionId\":\"\(try wireId(id))\",\"seconds\":\(max(0, seconds))"
        let target = address()
        let _: AnyReply = try await sessionsRequest(target, "endCall", fields: fields)
    }
}

private struct ToldReply: Decodable, Sendable { let told: Bool }
