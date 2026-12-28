import Foundation

/// Opens a connection to the audio core, starting it when it does not run.
public typealias ConnectAudioCore = @Sendable () async throws -> AudioConnection

/// One connection to the audio core. What it prepared stays loaded while it is open, and the core ends when its last client leaves, so whoever
/// opens one closes it. What a stream or an utterance is told comes in order, and before the reply of the request that asked for it.
public final class AudioConnection: Sendable {
    private let service: ServiceConnection
    private let routes = Routes()

    private init(service: ServiceConnection) { self.service = service }

    public static func open(path: String) async throws -> AudioConnection {
        let connection = AudioConnection(service: try await ServiceConnection.open(.unix(path: path)))
        let routes = connection.routes
        await connection.service.observe(lines: { routes.take($0) }, ended: { routes.end() })
        return connection
    }

    public func close() { Task { [service] in await service.close() } }

    public func isOpen() async -> Bool { await service.isOpen }

    @discardableResult
    private func ask<Reply: Decodable & Sendable>(_ request: AudioRequest, as type: Reply.Type = Nothing.self, timeout: Duration = .seconds(30)) async throws -> Reply {
        let (cmd, fields) = request.wire
        return try await service.request(cmd, fields, as: type, timeout: timeout)
    }

    private struct Nothing: Decodable, Sendable {}
    private struct Models: Decodable, Sendable { let models: [AudioModelStatus] }
    /// A model loads in seconds, and a long text is said slower than that.
    private static let slow = Duration.seconds(180)

    public func models() async throws -> [AudioModelStatus] { try await ask(.models, as: Models.self).models }

    public func prepare(_ model: String) async throws { try await ask(.prepare(model: model), timeout: Self.slow) }

    public func delete(_ model: String) async throws { try await ask(.deleteModel(model: model)) }

    /// Downloads a model and returns when it is there; cancelling the task cancels the download. Throws the core's refusal when it fails.
    public func download(_ model: String, progress: @MainActor @Sendable (Double) -> Void) async throws {
        do {
            try await ask(.download(model: model))
            try await follow(model, progress: progress)
        } catch {
            // a task of its own: a cancelled one sends nothing
            if Task.isCancelled { try await Task { try await ask(.cancelDownload(model: model)) }.value }
            throw Task.isCancelled ? CancellationError() : error
        }
    }

    private func follow(_ model: String, progress: @MainActor @Sendable (Double) -> Void) async throws {
        let (told, out) = AsyncStream<[AudioModelStatus]>.makeStream()
        routes.onModels { list in if let list { out.yield(list) } else { out.finish() } }
        defer { routes.onModels(nil) }
        // read after the listening starts, so what was told before it is not missed
        out.yield(try await models())
        for await list in told {
            switch list.first(where: { $0.id == model })?.state {
            case .downloading(let part): await progress(part)
            case .ready: return
            case .failed(let refusal): throw ControlError.remote(refusal)
            case .absent, nil: throw CancellationError()
            }
        }
        throw ControlError.closed
    }

    /// Begins to hear; `heard` is told what comes of it, `failed` when the core goes away too.
    public func listen(_ stream: String, model: String, language: String?, how: AudioHow, heard: @escaping @Sendable (AudioHeard) -> Void) async throws {
        routes.hear(stream, heard)
        try await ask(.listen(stream: stream, model: model, language: language, how: how), timeout: Self.slow)
    }

    /// 16 kHz mono.
    public func hear(_ stream: String, _ samples: [Float]) async throws { try await ask(.hear(stream: stream, sound: AudioSound.encode(samples))) }
    public func follow(_ stream: String, on: Bool) async throws { try await ask(.follow(stream: stream, on: on)) }
    public func forget(_ stream: String) async throws { try await ask(.forget(stream: stream)) }
    public func finish(_ stream: String) async throws { try await ask(.finish(stream: stream)) }

    public func leave(_ stream: String) async throws {
        routes.hear(stream, nil)
        try await ask(.leave(stream: stream))
    }

    /// Says a text; `sound` gets all of it, with its rate, before this returns.
    public func speak(_ utterance: String, model: String, voice: String, language: String, text: String, sound: @escaping @Sendable ([Float], Double) -> Void) async throws {
        routes.sound(utterance, sound)
        defer { routes.sound(utterance, nil) }
        try await ask(.speak(utterance: utterance, model: model, voice: voice, language: language, text: text), timeout: Self.slow)
    }

    public func hush(_ utterance: String) async throws { try await ask(.hush(utterance: utterance)) }

    /// Who is told of the lines with no id.
    private final class Routes: @unchecked Sendable {
        private let lock = NSLock()
        private var streams: [String: @Sendable (AudioHeard) -> Void] = [:]
        private var utterances: [String: @Sendable ([Float], Double) -> Void] = [:]
        private var models: (@Sendable ([AudioModelStatus]?) -> Void)?

        func hear(_ stream: String, _ told: (@Sendable (AudioHeard) -> Void)?) { lock.withLock { streams[stream] = told } }
        func sound(_ utterance: String, _ told: (@Sendable ([Float], Double) -> Void)?) { lock.withLock { utterances[utterance] = told } }
        func onModels(_ told: (@Sendable ([AudioModelStatus]?) -> Void)?) { lock.withLock { models = told } }

        func take(_ line: Data) {
            guard let notice = try? JSONDecoder().decode(AudioNotice.self, from: line) else { return }
            switch notice {
            case .models(let list): lock.withLock { models }?(list)
            case .heard(let stream, let heard): lock.withLock { streams[stream] }?(heard)
            case .sound(let utterance, let sound, let rate): lock.withLock { utterances[utterance] }?(AudioSound.decode(sound), rate)
            }
        }

        func end() {
            let (gone, told) = lock.withLock {
                defer { (streams, utterances, models) = ([:], [:], nil) }
                return (Array(streams.values), models)
            }
            for stream in gone { stream(.failed(.audioCoreGone)) }
            told?(nil)
        }
    }
}

extension Refusal {
    /// The core went away: the same words as for a stream it no longer holds.
    public static let audioCoreGone = Refusal(code: "audio.unknownStream", text: "It is no longer listening")
}

extension DictationFailure {
    /// Why something asked of the audio core did not happen.
    public static func audioCore(_ error: Error) -> DictationFailure {
        if let failure = error as? DictationFailure { return failure }
        if case .remote(let refusal) = error as? ControlError { return DictationFailure(.audioCore(refusal)) }
        return DictationFailure(.audioCore(.audioCoreGone))
    }
}
