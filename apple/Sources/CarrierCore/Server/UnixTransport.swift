import Foundation

/// The local connection: a service's own Unix socket, newline-delimited.
/// A POSIX socket and not Network.framework, because a missing or stale socket must fail at once (that is how the app tells that a host is not running)
/// and a path that does not fit in `sun_path` is refused here instead of crashing. The socket is read on a thread of its own and written on a serial queue, so
/// nothing waits on a cooperative thread.
public final class UnixTransport: Transport, @unchecked Sendable {
    public let messages: AsyncThrowingStream<Data, Error>
    private let fd: Int32
    private let writes = DispatchQueue(label: "carrier.unix-transport.write")
    private let state = NSLock()
    private var live = true

    private init(fd: Int32, messages: AsyncThrowingStream<Data, Error>) {
        self.fd = fd
        self.messages = messages
    }

    /// Connects to the socket at `path`: throws `ControlError.closed` when there is no one to talk to (no socket file, nobody listening, a path that does not fit).
    public static func connect(path: String) throws -> UnixTransport {
        var address = sockaddr_un()
        let capacity = MemoryLayout.size(ofValue: address.sun_path)
        guard path.utf8.count < capacity else { throw ControlError.closed }
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.utf8) }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw ControlError.closed }
        // a write to a service that just quit must fail, not raise SIGPIPE
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard connected == 0 else {
            Darwin.close(fd)
            throw ControlError.closed
        }
        return over(fd: fd)
    }

    /// The transport over a connected socket, which it closes when it is released.
    static func over(fd: Int32) -> UnixTransport {
        let (stream, continuation) = AsyncThrowingStream<Data, Error>.makeStream()
        let transport = UnixTransport(fd: fd, messages: stream)
        continuation.onTermination = { [weak transport] _ in transport?.close() }
        let reader = Thread { [transport] in transport.read(into: continuation) }
        reader.name = "carrier.unix-transport.read"
        reader.start()
        return transport
    }

    public func send(_ message: Data) async throws {
        guard state.withLock({ live }) else { throw ControlError.closed }
        var line = message
        line.append(0x0A)
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            writes.async {
                var sent = 0
                while sent < line.count {
                    let n = line.withUnsafeBytes { Darwin.write(self.fd, $0.baseAddress! + sent, line.count - sent) }
                    if n > 0 {
                        sent += n
                    } else if n < 0 && errno == EINTR {
                        continue
                    } else {
                        done.resume(throwing: ControlError.closed)
                        return
                    }
                }
                done.resume()
            }
        }
    }

    public var isOpen: Bool {
        guard state.withLock({ live }) else { return false }
        var byte: UInt8 = 0
        let n = recv(fd, &byte, 1, MSG_PEEK | MSG_DONTWAIT)
        if n == 0 { return false }
        return n > 0 || errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR
    }

    /// The fd is closed only when the transport is released, so that no write or shutdown can reach an fd the process has since been given for another file.
    deinit { Darwin.close(fd) }

    public func close() {
        // shutdown wakes the reader and fails a write; the fd stays open until `deinit`
        state.withLock {
            guard live else { return }
            shutdown(fd, SHUT_RDWR)
        }
    }

    /// Reads until the peer closes or the socket breaks, handing over each line.
    private func read(into continuation: AsyncThrowingStream<Data, Error>.Continuation) {
        defer { state.withLock { live = false } }
        var buffer = Data()
        var scanned = 0
        var space = [UInt8](repeating: 0, count: 32 * 1024)
        while true {
            let n = space.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress, $0.count) }
            if n < 0 && errno == EINTR { continue }
            guard n > 0 else {
                // an end with half a line is a connection that broke; one on a line's end is a close
                continuation.finish(throwing: buffer.isEmpty ? nil : ControlError.closed)
                return
            }
            buffer.append(contentsOf: space[..<n])
            while let end = buffer[scanned...].firstIndex(of: 0x0A) {
                let line = Data(buffer[..<end])
                buffer.removeSubrange(...end)
                scanned = 0
                if !line.isEmpty { continuation.yield(line) }
            }
            scanned = buffer.count
            guard buffer.count <= maxMessageBytes else {
                continuation.finish(throwing: ControlError.badLine)
                return
            }
        }
    }
}
