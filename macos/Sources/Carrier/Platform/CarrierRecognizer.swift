import AVFoundation
import CarrierCore
import Foundation

/// The audio core's recognizer: the audio goes to `carrier audio-host`, which makes the partial text itself. The connection is kept while a model
/// is, since the core holds what a client prepared and ends when its last client leaves.
actor CarrierRecognizer: Recognizer {
    nonisolated let id = RecognizerID.carrier
    nonisolated let models = AudioCatalog.hearing
    private let connect: ConnectAudioCore
    private let preferredLanguages: [String]
    private var opening: Task<AudioConnection, Error>?
    private var prepared: (model: String, language: String?)?

    init(connect: @escaping ConnectAudioCore, preferredLanguages: [String] = Locale.preferredLanguages) {
        self.connect = connect
        self.preferredLanguages = preferredLanguages
    }

    func prepare(_ model: SpeechModel) async throws {
        let chosen = languageChoices(for: model, macOSLanguages: preferredLanguages, saved: AppPreferences().dictationLanguage).selected
        do {
            let connection = try await live()
            try await connection.prepare(AudioCatalog.coreID(model))
        } catch {
            throw DictationFailure.audioCore(error)
        }
        prepared = (AudioCatalog.coreID(model), chosen == automaticLanguage ? nil : chosen)
    }

    func release() async {
        let held = opening
        (opening, prepared) = (nil, nil)
        (try? await held?.value)?.close()
    }

    private func live() async throws -> AudioConnection {
        if let opening, let connection = try? await opening.value, await connection.isOpen() { return connection }
        let connect = connect
        let next = Task { try await connect() }
        opening = next
        return try await next.value
    }

    nonisolated func recognize(_ audio: AsyncStream<CarrierCore.AudioBuffer>) -> AsyncStream<DictationEvent> {
        let (events, out) = AsyncStream<DictationEvent>.makeStream()
        let work = Task { await run(audio, into: out) }
        out.onTermination = { if case .cancelled = $0 { work.cancel() } }
        return events
    }

    private func run(_ audio: AsyncStream<CarrierCore.AudioBuffer>, into out: AsyncStream<DictationEvent>.Continuation) async {
        defer { out.finish() }
        guard let prepared, let connection = try? await opening?.value else { return _ = out.yield(.failed(DictationFailure(.modelNotPrepared))) }
        let stream = UUID().uuidString
        let (ends, ended) = AsyncStream<Void>.makeStream()
        do {
            try await connection.listen(stream, model: prepared.model, language: prepared.language, how: .dictation) { heard in
                switch heard {
                case .partial(let firm, let tentative): out.yield(.partial(firm: firm, tentative: tentative))
                case .final(let text): out.yield(.final(text))
                case .failed(let refusal):
                    out.yield(.failed(DictationFailure(.audioCore(refusal))))
                    ended.finish()
                case .ended: ended.finish()
                case .began, .talking, .nothing, .said: break
                }
            }
            try await Self.send(audio, to: stream, over: connection)
            for await _ in ends {}
        } catch {
            if Task.isCancelled == false { out.yield(.failed(DictationFailure.audioCore(error))) }
        }
        // a task of its own: a cancelled one sends nothing. One that ended is already gone there
        if Task.isCancelled { _ = await Task { try? await connection.leave(stream) }.value }
    }

    /// In pieces of 100 ms of 16 kHz mono, each sent once the one before is taken, so they arrive in order.
    private static func send(_ audio: AsyncStream<CarrierCore.AudioBuffer>, to stream: String, over connection: AudioConnection) async throws {
        let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: CallAudio.heardRate, channels: 1, interleaved: false)!
        var converter: CaptureConverter?
        var pending: [Float] = []
        for await buffer in audio {
            if converter == nil { converter = CaptureConverter(from: buffer.sampleRate, to: target) }
            guard let heard = converter?.convert(buffer), let samples = heard.floatChannelData?[0] else { continue }
            pending += UnsafeBufferPointer(start: samples, count: Int(heard.frameLength))
            guard pending.count >= 1_600 else { continue }
            try await connection.hear(stream, pending)
            pending = []
        }
        try Task.checkCancellation()
        if pending.isEmpty == false { try await connection.hear(stream, pending) }
        try await connection.finish(stream)
    }
}
