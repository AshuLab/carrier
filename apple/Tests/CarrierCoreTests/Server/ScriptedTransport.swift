import Foundation
@testable import CarrierCore

/// A transport with no socket: the test plays the service. What the connection sends is read with `nextSent()`, what the service says is given with `say`.
final class ScriptedTransport: Transport, @unchecked Sendable {
    let messages: AsyncThrowingStream<Data, Error>
    private let inbound: AsyncThrowingStream<Data, Error>.Continuation
    private let sent: AsyncStream<Data>
    private let sentContinuation: AsyncStream<Data>.Continuation
    private var iterator: AsyncStream<Data>.Iterator
    private let lock = NSLock()
    private var closedCount = 0
    private var probed: [Duration] = []

    init() {
        (messages, inbound) = AsyncThrowingStream<Data, Error>.makeStream()
        (sent, sentContinuation) = AsyncStream<Data>.makeStream()
        iterator = sent.makeAsyncIterator()
    }

    func send(_ message: Data) async throws { sentContinuation.yield(message) }

    func close() {
        lock.withLock { closedCount += 1 }
        inbound.finish()
    }

    var isOpen: Bool { lock.withLock { closedCount == 0 } }

    var closes: Int { lock.withLock { closedCount } }

    func probe(within limit: Duration) async { lock.withLock { probed.append(limit) } }
    var probes: [Duration] { lock.withLock { probed } }

    func say(_ text: String) { inbound.yield(Data(text.utf8)) }
    func end(throwing error: Error? = nil) { inbound.finish(throwing: error) }

    /// The next message the connection sent, as an object.
    func nextSent() async -> [String: Any] {
        guard let data = await iterator.next() else { return [:] }
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }
}

let helloText = #"{"event":"hello","protocol":3,"version":"9.9.9"}"#

func ok(_ id: Int, _ data: String) -> String { #"{"id":\#(id),"ok":true,"data":\#(data)}"# }

struct Counted: Codable, Equatable, Sendable { let n: Int }
struct Ask: Encodable, Sendable { let name: String }
