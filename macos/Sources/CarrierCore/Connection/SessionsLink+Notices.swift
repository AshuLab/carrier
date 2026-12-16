import Foundation

// The notices of a topic that says only a revision (the offers, the projects, the engine config): the host is told on the kept connection which topics to push, and the caller reads when the revision is not the one it holds.

extension SessionsLink {
    /// One element (the revision the host's offers now have) each time the host says its agents or accounts changed, for as long as the stream is iterated: the host is told on this connection, as for the sessions.
    /// nil for a host that refuses or cannot be asked now; the caller then asks again later. The stream ends when the host stops pushing.
    public func offerNotices() async -> AsyncStream<String>? {
        await revisions(wanted: \.offers, watch: { board.watchOffers($0) }, unwatch: { [board] in board.unwatchOffers($0) })
    }

    /// One element (the revision the host's projects list has) each time the host says it changed, and when a connection is subscribed to it, for as long as the stream is iterated: the caller reads `listProjects` when it is not the
    /// revision it holds. The host is told on this connection, as for the sessions and the offers. nil for a host that refuses or cannot be
    /// asked now; the caller then asks again later. The stream ends when the host stops pushing.
    public func projectNotices() async -> AsyncStream<String>? {
        await revisions(wanted: \.projects, watch: { board.watchProjects($0) }, unwatch: { [board] in board.unwatchProjects($0) })
    }

    /// One element (the revision the host's `engine.json` has) each time the host says it changed, and when a connection is subscribed to it, for as long as the stream is iterated: the caller reads `getEngineConfig` when it is not
    /// the revision it holds. The host is told on this connection, as for the projects. nil for a host that refuses or cannot be asked now; the caller then asks again later. The stream ends when the host stops pushing.
    public func engineConfigNotices() async -> AsyncStream<String>? {
        await revisions(wanted: \.engineConfig, watch: { board.watchEngineConfig($0) }, unwatch: { [board] in board.unwatchEngineConfig($0) })
    }

    /// The stream of the revisions a topic says; `watch` registers it on the board and `unwatch` takes it off when it ends, and the host is told what to push before it is returned.
    func revisions(wanted: KeyPath<Subscription, Bool>, watch: (AsyncStream<String>.Continuation) -> Int, unwatch: @escaping @Sendable (Int) -> Void) async -> AsyncStream<String>? {
        let (stream, continuation) = AsyncStream.makeStream(of: String.self, bufferingPolicy: .bufferingNewest(1))
        let token = watch(continuation)
        continuation.onTermination = { [weak self] _ in
            unwatch(token)
            Task { await self?.resubscribe() }
        }
        do { try await connection.perform(address) { try await self.prepare($0) } } catch {
            continuation.finish()
            return nil
        }
        guard await isLive(sessions: false), live?.sent[keyPath: wanted] == true else {
            continuation.finish()
            return nil
        }
        return stream
    }
}
