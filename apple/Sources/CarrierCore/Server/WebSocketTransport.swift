import Foundation
import Synchronization

/// The remote connection: a WebSocket to the `carrier server` of another machine (`ws://host:port/sessions`), one JSON message per text frame, the token in
/// `Authorization: Bearer`. The server refuses a bad token with a 401 and a device the person blocked with a 403 (a browser gets one too, and the app never is one), and the refusal is told as such, not as a closed socket.
public final class WebSocketTransport: Transport, @unchecked Sendable {
    public let messages: AsyncThrowingStream<Data, Error>
    private let task: URLSessionWebSocketTask
    private let session: URLSession
    private let continuation: AsyncThrowingStream<Data, Error>.Continuation
    private let tasks = Mutex<[Task<Void, Never>]>([])
    /// When the server was last heard from: a message or a pong.
    private let heard = Mutex(ContinuousClock.now)
    /// Set by `close`: the task's own state follows its cancel a moment later.
    private let closed = Mutex(false)

    /// Opens the WebSocket at `url` and starts reading it; whether the server accepted it is known by the first message or by the failure of `messages`.
    /// A socket can die without saying (a sleep, a change of network), so after `idle` with nothing received it is probed, with `patience` to answer.
    public init(url: URL, token: String, idle: Duration = .seconds(10), patience: Duration = .seconds(15)) {
        var request = URLRequest(url: url)
        // no token is a server that knows this Mac by its Tailscale account: the request goes with no header
        if token.isEmpty == false { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        // a session of its own: it holds no cookies and no cache, and invalidating it at the end releases the task
        session = URLSession(configuration: .ephemeral)
        task = session.webSocketTask(with: request)
        task.maximumMessageSize = maxMessageBytes
        (messages, continuation) = AsyncThrowingStream<Data, Error>.makeStream()
        task.resume()
        let task = task
        let continuation = continuation
        let reader = Task.detached { [weak self] in
            do {
                while true {
                    let message = try await task.receive()
                    self?.hear()
                    switch message {
                    case .string(let text): continuation.yield(Data(text.utf8))
                    case .data: throw ControlError.badLine
                    @unknown default: throw ControlError.badLine
                    }
                }
            } catch {
                continuation.finish(throwing: WebSocketTransport.failure(of: task, error))
                self?.close()
            }
        }
        let heartbeat = Task.detached { [weak self] in
            // a probe of a connection that ended returns at once: going on would spin, and hold the thread that the reader needs to close it
            while Task.isCancelled == false, self?.isOpen == true {
                guard let due = self?.heard.withLock({ $0 }).advanced(by: idle) else { return }
                if ContinuousClock.now < due {
                    try? await Task.sleep(until: due, clock: .continuous)
                } else {
                    await self?.probe(within: patience)
                }
            }
        }
        tasks.withLock { $0 = [reader, heartbeat] }
        continuation.onTermination = { [weak self] _ in self?.close() }
    }

    private func hear() { heard.withLock { $0 = .now } }

    public func probe(within limit: Duration) async {
        let asked = ContinuousClock.now
        // the handler can come late, with an error or twice: it only records
        task.sendPing { [weak self] error in if error == nil { self?.hear() } }
        while heard.withLock({ $0 }) < asked, isOpen {
            guard ContinuousClock.now < asked + limit else {
                // closed first, so whoever hears of the end already finds it not open
                close()
                return continuation.finish(throwing: ControlError.closed)
            }
            do { try await Task.sleep(for: min(limit / 10, .milliseconds(100))) } catch { return }
        }
    }

    public func send(_ message: Data) async throws {
        do { try await task.send(.string(String(decoding: message, as: UTF8.self))) } catch { throw WebSocketTransport.failure(of: task, error) }
    }

    public var isOpen: Bool { closed.withLock { $0 } == false && task.state == .running }

    public func close() {
        closed.withLock { $0 = true }
        task.cancel(with: .normalClosure, reason: nil)
        tasks.withLock { $0.forEach { $0.cancel() } }
        session.invalidateAndCancel()
    }

    /// What a failed read or write was: the server's refusal when the upgrade was answered with an error status, `badLine` for what is not a message,
    /// and a closed connection for the rest.
    static func failure(of task: URLSessionWebSocketTask, _ error: Error) -> Error {
        if let error = error as? ControlError { return error }
        let answer = task.response as? HTTPURLResponse
        switch answer?.statusCode {
        case 401: return ControlError.remote(.serverUnauthorized)
        case 403 where answer?.saysBlocked == true: return ControlError.remote(.serverBlocked)
        case 404: return ControlError.remote(.serverHasNoService)
        case 503 where answer?.saysUnanswered == true: return ControlError.unanswered
        case 503: return ControlError.remote(.serverServiceDown)
        default: return ControlError.closed
        }
    }
}
