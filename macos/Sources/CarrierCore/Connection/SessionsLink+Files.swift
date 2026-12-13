import Foundation

// The file explorer's notices (docs/specs/file-explorer.md, "Following changes"): the host is told on the kept connection which sessions' folders to say changes of.

extension SessionsLink {
    /// One element each time the host says something under the folder of the session changed or its turn ended, and when the connection is subscribed again (what changed while it was down is read again), for as long as
    /// the stream is iterated. The host is told on this connection, as for the conversations, but names no session to keep awake. nil for a host that refuses, a session beyond the 50 a connection takes, or one
    /// that cannot be asked now: the caller then reads only when the person acts. The stream ends when the host stops pushing.
    public func fileNotices(_ id: String) async -> AsyncStream<Void>? {
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        guard let token = board.addFiles(id, continuation) else { return nil }
        continuation.onTermination = { [weak self] _ in Task { await self?.stopFiles(id, token) } }
        do { try await connection.perform(address) { try await self.prepare($0) } } catch {
            continuation.finish()
            return nil
        }
        guard await isLive(sessions: false), live?.sent.files.contains(id) == true else {
            continuation.finish()
            return nil
        }
        return stream
    }

    private func stopFiles(_ id: String, _ token: Int) async {
        board.removeFiles(id, token)
        await resubscribe()
    }
}
