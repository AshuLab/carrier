import Foundation

/// One connection to a service, kept between requests: what the app asks again and again (a list, a conversation's events, the hello's capabilities) goes
/// through it, so a poll opens no connection and a hello is read once.
/// It is opened when there is none, when the service went away, or when the address is another one (the person changed server), and a request that finds it
/// closed is made once more on a new one, since the service may have been replaced since the last request. An error reply is the caller's and the connection stays;
/// any other failure drops it.
actor KeptConnection {
    private var current: (address: ServiceAddress, connection: ServiceConnection)?
    private var opening: (address: ServiceAddress, task: Task<ServiceConnection, Error>)?

    /// Runs `work` on the connection to `address`.
    func perform<Value: Sendable>(_ address: ServiceAddress, _ work: @Sendable (ServiceConnection) async throws -> Value) async throws -> Value {
        for attempt in 0..<2 {
            let (connection, reused) = try await connection(for: address)
            do { return try await work(connection) } catch {
                if error is CancellationError { throw error }
                if case ControlError.remote = error { throw error }
                drop(connection)
                // a connection that had been idle may have been closed by a service that went away a moment ago
                if let error = error as? ControlError, error == .closed, reused, attempt == 0 { continue }
                throw error
            }
        }
        throw ControlError.closed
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
        defer { if opening?.address == address { opening = nil } }
        let connection = try await task.value
        current = (address, connection)
        return (connection, false)
    }

    private func drop(_ connection: ServiceConnection) {
        if current?.connection === connection { current = nil }
        Task { await connection.close() }
    }
}
