import Foundation

/// A connection to one service of a server, over any `Transport` (docs/adr/server/0069): it reads the hello, refuses a protocol the app does not speak,
/// and matches each reply to its request by `id`, so any number of requests can wait at once and the connection does not depend on the service answering
/// them in order. A request that is not answered in time, or is cancelled, stops waiting and its reply, if it comes, is dropped.
/// Nothing here knows which transport is under it, or which service is on the other side: the typed clients above know the requests.
public actor ServiceConnection {
    /// What the service says about itself on connect.
    public struct Hello: Equatable, Sendable {
        public let protocolVersion: Int
        public let version: String?
    }

    private struct Pending {
        let done: CheckedContinuation<Data, Error>
        let timer: Task<Void, Never>
    }

    private let transport: any Transport
    private var pending: [Int: Pending] = [:]
    private var lastId = 0
    private var reader: Task<Void, Never>?
    private var helloResult: Result<Data, Error>?
    private var helloWaiter: CheckedContinuation<Data, Error>?
    private var ended: Error?
    private var onNotice: (@Sendable (HostNotice) -> Void)?
    private var onEnd: (@Sendable () -> Void)?
    private var onLine: (@Sendable (Data) -> Void)?
    public private(set) var hello = Hello(protocolVersion: 0, version: nil)

    /// Whether the service can still be asked.
    public var isOpen: Bool { ended == nil && transport.isOpen }

    private init(transport: any Transport) { self.transport = transport }

    /// Reads the hello from `transport` and checks the protocol. Throws `ControlError.timeout` when the service says nothing in `timeout`,
    /// `.remote` with the sentence that says which side to update when the protocols differ, and `.badLine` when the first message is not a hello.
    /// The transport is closed when this throws.
    public static func open(_ transport: any Transport, timeout: Duration = .seconds(5)) async throws -> ServiceConnection {
        let connection = ServiceConnection(transport: transport)
        await connection.start()
        do {
            try await connection.readHello(timeout: timeout)
            return connection
        } catch {
            await connection.close()
            throw error
        }
    }

    /// Asks the transport for proof of life and ends the connection when none comes in `limit`.
    public nonisolated func probe(within limit: Duration) async { await transport.probe(within: limit) }

    /// `probe` after a signal (a wake, a change of network): a pong waits behind the frame being sent, so a connection with a request waiting is given longer.
    public func probe() async { await probe(within: .seconds(pending.isEmpty ? 5 : 15)) }

    /// Ends the connection: every request that waits fails with `ControlError.closed`.
    public func close() {
        transport.close()
        end(ControlError.closed)
    }

    /// Tells `notice` each change the service announces on its own (a line with an `event` and no `id`), in the order they come and before any reply that comes after them,
    /// and `ended` once when the connection ends, whoever ends it: the service, a break, or this side (the kept connection closes one whose request failed, and a loop that waits on it must hear of that too). A second call replaces the first;
    /// on a connection that already ended, `ended` is called at once.
    func observe(notice: @escaping @Sendable (HostNotice) -> Void, ended: @escaping @Sendable () -> Void) {
        onNotice = notice
        onEnd = ended
        if self.ended != nil { ended() }
    }

    /// The same for a service whose notices are its own: each line with an `event` and no `id`, as it is.
    func observe(lines: @escaping @Sendable (Data) -> Void, ended: @escaping @Sendable () -> Void) {
        onLine = lines
        onEnd = ended
        if self.ended != nil { ended() }
    }

    /// Sends `command` with `params` and waits for its reply; returns the reply's `data`, decoded as `Reply`.
    /// Throws `.remote` for an error reply, `.timeout`, `.closed`, `.badLine` for a reply that does not decode, and `CancellationError` when the caller is cancelled.
    public nonisolated func request<Params: Encodable & Sendable, Reply: Decodable & Sendable>(
        _ command: String, _ params: Params, as type: Reply.Type = Reply.self, timeout: Duration = .seconds(30)
    ) async throws -> Reply {
        let line = try await exchange(command, try JSONEncoder().encode(params), timeout: timeout)
        return try ServiceConnection.data(of: line, as: Reply.self)
    }

    /// `request` for a command whose parameters are already JSON: `fields` is the rest of the request object (`,"lines":60`), built by the caller from checked values.
    public nonisolated func request<Reply: Decodable & Sendable>(
        _ command: String, fields: String, as type: Reply.Type = Reply.self, timeout: Duration = .seconds(30)
    ) async throws -> Reply {
        let line = try await exchange(command, Data(("{" + fields.dropFirst() + "}").utf8), timeout: timeout)
        return try ServiceConnection.data(of: line, as: Reply.self)
    }

    /// `request` for a command with no parameters whose reply is not read.
    public nonisolated func request(_ command: String, timeout: Duration = .seconds(30)) async throws {
        _ = try await exchange(command, Data("{}".utf8), timeout: timeout)
    }

    /// The `data` of an ok reply as `Reply`; a reply with no `data` (or `null`) is read as `null`, which a `Reply` that reads nothing accepts.
    private static func data<Reply: Decodable>(of line: Data, as type: Reply.Type) throws -> Reply {
        let signpost = Signposts.poll.beginInterval("reply decode", id: Signposts.poll.makeSignpostID())
        defer { Signposts.poll.endInterval("reply decode", signpost, "\(line.count) bytes") }
        do {
            // the bytes go with the decoder: a reply holds maps the server orders, which a dictionary cannot keep (`OrderedMap`)
            let decoder = JSONDecoder()
            decoder.userInfo[.rawReply] = line
            if let data = try decoder.decode(Answer<Reply>.self, from: line).data { return data }
            return try JSONDecoder().decode(Reply.self, from: Data("null".utf8))
        } catch {
            throw ControlError.badLine
        }
    }

    private struct Answer<Payload: Decodable>: Decodable {
        let data: Payload?
    }

    // MARK: reading

    private func start() {
        reader = Task { [transport] in
            do {
                for try await message in transport.messages { receive(message) }
                end(ControlError.closed)
            } catch {
                end(error)
            }
        }
    }

    private func receive(_ message: Data) {
        guard helloResult == nil else { return reply(message) }
        helloResult = .success(message)
        helloWaiter?.resume(returning: message)
        helloWaiter = nil
    }

    private func reply(_ line: Data) {
        let signpost = Signposts.poll.beginInterval("reply envelope", id: Signposts.poll.makeSignpostID())
        let decoded = try? JSONDecoder().decode(Envelope.self, from: line)
        Signposts.poll.endInterval("reply envelope", signpost, "\(line.count) bytes")
        guard let envelope = decoded else { return }
        // a notice is the service speaking first: it has an `event` and no `id`, so it is never the reply of a request
        if envelope.id == nil, envelope.event != nil {
            if let notice = HostNotice(line: line) { onNotice?(notice) }
            onLine?(line)
            return
        }
        // an error with no id (a line the service could not read) can only be about a request that waits: the oldest
        guard let id = envelope.id ?? (envelope.ok == false ? pending.keys.min() : nil), let waiting = pending.removeValue(forKey: id) else { return }
        waiting.timer.cancel()
        if envelope.ok == true {
            waiting.done.resume(returning: line)
        } else if let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any] {
            waiting.done.resume(throwing: ControlError.remote(Refusal.read(object)))
        } else {
            waiting.done.resume(throwing: ControlError.badLine)
        }
    }

    private struct Envelope: Decodable {
        let id: Int?
        let ok: Bool?
        let event: String?
    }

    /// The connection is over: what waits fails with `error`, and nothing is asked after. An observer is told.
    private func end(_ error: Error) {
        guard ended == nil else { return }
        ended = error
        onEnd?()
        reader?.cancel()
        let waiting = pending
        pending = [:]
        for entry in waiting.values {
            entry.timer.cancel()
            entry.done.resume(throwing: error)
        }
        helloWaiter?.resume(throwing: error)
        helloWaiter = nil
    }

    // MARK: the hello

    private func readHello(timeout: Duration) async throws {
        let timer = Task { [weak self] in
            try? await Task.sleep(for: timeout)
            guard !Task.isCancelled else { return }
            await self?.helloTimedOut()
        }
        defer { timer.cancel() }
        let line = try await nextHello()
        guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any], object["event"] as? String == "hello",
            let protocolVersion = object["protocol"] as? Int
        else { throw ControlError.badLine }
        if let refusal = protocolMatch(protocolVersion).refusal { throw ControlError.remote(refusal) }
        hello = Hello(protocolVersion: protocolVersion, version: object["version"] as? String)
    }

    private func helloTimedOut() {
        guard helloResult == nil else { return }
        helloResult = .failure(ControlError.timeout)
        helloWaiter?.resume(throwing: ControlError.timeout)
        helloWaiter = nil
    }

    private func nextHello() async throws -> Data {
        if let result = helloResult { return try result.get() }
        if let ended { throw ended }
        return try await withCheckedThrowingContinuation { helloWaiter = $0 }
    }

    // MARK: requests

    private func exchange(_ command: String, _ params: Data, timeout: Duration) async throws -> Data {
        try Task.checkCancellation()
        guard var object = try? JSONSerialization.jsonObject(with: params) as? [String: Any] else { throw ControlError.badLine }
        let id = try take()
        object["id"] = id
        object["cmd"] = command
        let message = try JSONSerialization.data(withJSONObject: object)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (done: CheckedContinuation<Data, Error>) in
                wait(id, done, timeout: timeout)
                Task { await send(message, id: id) }
            }
        } onCancel: {
            Task { await self.abandon(id, CancellationError()) }
        }
    }

    /// The next request number, when the connection is still open.
    private func take() throws -> Int {
        if let ended { throw ended }
        lastId += 1
        return lastId
    }

    private func wait(_ id: Int, _ done: CheckedContinuation<Data, Error>, timeout: Duration) {
        let timer = Task { [weak self] in
            try? await Task.sleep(for: timeout)
            guard !Task.isCancelled else { return }
            await self?.abandon(id, ControlError.timeout)
        }
        pending[id] = Pending(done: done, timer: timer)
    }

    private func send(_ message: Data, id: Int) async {
        do { try await transport.send(message) } catch { abandon(id, error) }
    }

    /// Stops waiting for `id` with `error`; a reply that comes later finds nobody and is dropped.
    private func abandon(_ id: Int, _ error: Error) {
        guard let waiting = pending.removeValue(forKey: id) else { return }
        waiting.timer.cancel()
        waiting.done.resume(throwing: error)
    }
}
