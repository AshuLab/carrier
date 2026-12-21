import Foundation
import Synchronization

/// The remote connection: a WebSocket to the `carrier server` of another machine (`ws://host:port/sessions`), one JSON message per text frame, the token in
/// `Authorization: Bearer`. The server refuses a bad token with a 401 and a device the person blocked with a 403 (a browser gets one too, and the app never is one), and the refusal is told as such, not as a closed socket.
public final class WebSocketTransport: Transport, @unchecked Sendable {
    public let messages: AsyncThrowingStream<Data, Error>
    private let task: URLSessionWebSocketTask
    private let session: URLSession
    private let continuation: AsyncThrowingStream<Data, Error>.Continuation
    private let reader = Mutex<Task<Void, Never>?>(nil)

    /// Opens the WebSocket at `url` and starts reading it; whether the server accepted it is known by the first message or by the failure of `messages`.
    public init(url: URL, token: String) {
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
        reader.withLock {
            $0 = Task.detached { [weak self] in
                do {
                    while true {
                        switch try await task.receive() {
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
        }
        continuation.onTermination = { [weak self] _ in self?.close() }
    }

    public func send(_ message: Data) async throws {
        do { try await task.send(.string(String(decoding: message, as: UTF8.self))) } catch { throw WebSocketTransport.failure(of: task, error) }
    }

    public var isOpen: Bool { task.state == .running }

    public func close() {
        task.cancel(with: .normalClosure, reason: nil)
        reader.withLock { $0?.cancel() }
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
        case 503: return ControlError.remote(.serverServiceDown)
        default: return ControlError.closed
        }
    }
}
