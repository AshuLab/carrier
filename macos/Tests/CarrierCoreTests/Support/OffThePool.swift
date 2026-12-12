import Foundation

/// Runs `work`, which blocks (a semaphore, a socket read), on a thread of its own and not on one of the cooperative pool: the tests run all at once, and a test that holds a pool thread while it waits for work that needs one
/// (`runBlocking`) leaves the tests that wait for a read or a notice without a thread to run on, which is how a full run times out where each test alone does not.
func offThePool<Value: Sendable>(_ work: @escaping @Sendable () -> Value) async -> Value {
    await withCheckedContinuation { done in DispatchQueue.global().async { done.resume(returning: work()) } }
}
