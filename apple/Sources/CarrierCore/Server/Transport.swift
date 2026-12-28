import Foundation

// How the app reaches a service of a server (docs/adr/server/0069): a transport carries whole JSON messages, in order, both ways, and knows nothing of what
// they say. The connection above it (`ServiceConnection`) reads the hello and matches replies to requests; the transports below are `UnixTransport`
// (the local connection) and `WebSocketTransport` (the remote one).

/// The services of a server a front-end can reach, named as the remote connection names them in its paths (`/engine`, `/sessions`).
public enum ServiceName: String, CaseIterable, Sendable {
    case engine, sessions, call
}

/// One way to carry JSON messages to a service. A message is one JSON object, without the newline that frames it on a socket.
public protocol Transport: Sendable {
    /// The messages the service sends, one per element, in order. It finishes when the service closes the connection and throws when the connection breaks
    /// (`ControlError.closed`, `.badLine` for what is not a message, or `.remote` when the service refuses the connection). A stream has one reader.
    var messages: AsyncThrowingStream<Data, Error> { get }

    /// Sends one message. Throws `ControlError.closed` when the connection is gone.
    func send(_ message: Data) async throws

    /// Whether the connection looks open, seen at once and without waiting: a connection kept between requests asks this before it is used again, so a service that was
    /// replaced is reconnected to and not found out by a failed request. A `false` is certain; a `true` is only what is known so far.
    var isOpen: Bool { get }

    /// Asks for proof of life now and ends the connection when none comes in `limit`. Probes made at once tolerate each other.
    func probe(within limit: Duration) async

    /// Ends the connection and finishes `messages`. Safe to call more than once.
    func close()
}

extension Transport {
    /// For a transport whose `isOpen` is already certain (the Unix socket) there is nothing to ask.
    public func probe(within limit: Duration) async {}
}

/// The most a message can hold: the sessions service's replies reach 1 MiB, and this leaves room over it.
let maxMessageBytes = 8 * 1024 * 1024
