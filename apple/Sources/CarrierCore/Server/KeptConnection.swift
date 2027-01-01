import Foundation

/// One connection to a service, kept between requests: what the app asks again and again (a list, a conversation's events, the hello's capabilities) goes
/// through it, so a poll opens no connection and a hello is read once.
/// It is opened when there is none, when the service went away, or when the address is another one (the person changed server), and a request that finds it
/// closed is made once more on a new one, since the service may have been replaced since the last request. An error reply, or one that does not decode, is the caller's and the connection stays;
/// any other failure drops it, except the first timeout of a remote connection: a slow path is not a dead one, so it is probed, and dropped when a later request times out too with no answer in between.
actor KeptConnection {
    private var current: (address: ServiceAddress, connection: ServiceConnection)?
    private var opening: (address: ServiceAddress, task: Task<ServiceConnection, Error>)?
    /// Bumped by each `letGo`: a request that began before it does not open another connection.
    private(set) var farewells = 0
    private var slow: (connection: ServiceConnection, since: ContinuousClock.Instant)?

    /// Runs `work` on the connection to `address`.
    func perform<Value: Sendable>(_ address: ServiceAddress, _ work: @Sendable (ServiceConnection) async throws -> Value) async throws -> Value {
        let farewell = farewells
        for attempt in 0..<2 {
            try Task.checkCancellation() // nobody waits for it, so it opens nothing
            let (connection, reused) = try await connection(for: address)
            let started = ContinuousClock.now
            do {
                let value = try await work(connection)
                answered(connection)
                return value
            } catch {
                if error is CancellationError { throw error }
                switch error {
                // a reply that does not decode came whole: a new connection would get the same one
                case ControlError.remote, ControlError.badLine:
                    answered(connection)
                    throw error
                default: break
                }
                if case ControlError.timeout = error, address.isLocal == false {
                    guard let slow, slow.connection === connection else {
                        self.slow = (connection, .now)
                        Task { await connection.probe(within: .seconds(15)) }
                        throw error
                    }
                    // a request that was already waiting when the first one ran out is the same stall, not a second one
                    if started < slow.since { throw error }
                }
                drop(connection)
                // a connection that had been idle may have been closed by a service that went away a moment ago
                if let error = error as? ControlError, error == .closed, reused, attempt == 0, farewell == farewells { continue }
                throw error
            }
        }
        throw ControlError.closed
    }

    /// Asks the connection in use for proof of life; one that gives none is ended.
    func probe() async { await current?.connection.probe() }

    /// Ends the connection in use and the one being opened: the next request opens another. A request that waits on the one in use gets `.closed`, and `perform` makes it again;
    /// one that waits for the one being opened may get that `.closed` itself, since a failure on a new connection is not tried again.
    func reset() {
        if let connection = current?.connection { drop(connection) }
        if let stale = opening?.task {
            opening = nil
            Task { try? await stale.value.close() }
        }
    }

    /// Ends the connection for good, as when the person removes the host: a request that waits on it fails and is not made again. One that begins later opens another.
    func letGo() {
        farewells += 1
        reset()
    }

    /// The connection gave an answer, so an earlier timeout on it says nothing any more. Long work says it at each reply.
    func answered(_ connection: ServiceConnection) {
        if slow?.connection === connection { slow = nil }
    }

    private func connection(for address: ServiceAddress) async throws -> (ServiceConnection, reused: Bool) {
        if let current, current.address == address, await current.connection.isOpen { return (current.connection, true) }
        if let opening, opening.address == address { return (try await opening.task.value, false) }
        if let stale = current?.connection {
            current = nil
            Task { await stale.close() }
        }
        let task = Task { try await ServiceConnection.open(address) }
        opening = (address, task)
        defer { if opening?.task == task { opening = nil } }
        let connection = try await task.value
        // one that was reset while it opened is not kept
        if opening?.task == task { current = (address, connection) }
        return (connection, false)
    }

    private func drop(_ connection: ServiceConnection) {
        if current?.connection === connection { current = nil }
        Task { await connection.close() }
    }
}
