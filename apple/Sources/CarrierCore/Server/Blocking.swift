import Foundation

/// Runs async work to its end and waits for it on the calling thread.
/// Only for the one place that must finish before the app quits (a setting still waiting is sent from `applicationWillTerminate`, which cannot suspend):
/// anywhere else, await the work.
func runBlocking<Value: Sendable>(_ work: @escaping @Sendable () async throws -> Value) throws -> Value {
    let outcome = LockedOutcome<Value>()
    let done = DispatchSemaphore(value: 0)
    Task.detached {
        do { outcome.set(.success(try await work())) } catch { outcome.set(.failure(error)) }
        done.signal()
    }
    done.wait()
    return try outcome.get()
}

private final class LockedOutcome<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var result: Result<Value, Error>?

    func set(_ result: Result<Value, Error>) { lock.withLock { self.result = result } }
    func get() throws -> Value { try lock.withLock { try (result ?? .failure(ControlError.closed)).get() } }
}
