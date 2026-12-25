import AVFoundation
import CarrierCore

/// The microphone and the speaker of a call on one engine with Apple's voice processing, which takes what the Mac plays out of what the microphone hears:
/// the person can talk over the voice without headphones.
final class CallAudio: @unchecked Sendable {
    static let voiceRate = 24_000.0
    static let heardRate = 16_000.0
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let voiceFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: voiceRate, channels: 1, interleaved: false)!
    private let lock = NSLock()
    private var waiting = 0
    private var startedPlaying: Date?
    private var ends = Date.distantPast
    // two and not a pair: each is written from its own thread
    private var heardBands = VoiceBands(sampleRate: 48_000)
    private var saidBands = VoiceBands(sampleRate: voiceRate)
    private var tracks = (heard: VoiceTrack(), said: VoiceTrack())
    private(set) var continuation: AsyncStream<[Float]>.Continuation?
    private var deviceWatch: NSObjectProtocol?

    /// Whether what the microphone hears is given to the call. It is drawn all the same, so the person sees that they are heard while the call is not answered yet.
    var gives: Bool { get { lock.withLock { giving } } set { lock.withLock { giving = newValue } } }
    private var giving = false

    /// How long the voice has been sounding without a break; nil in silence.
    var playingFor: TimeInterval? { lock.withLock { waiting > 0 ? startedPlaying.map { Date().timeIntervalSince($0) } : nil } }

    /// When what was given to play will have sounded.
    var playsUntil: Date { lock.withLock { ends } }

    /// The person and the voice as they sound at a moment, for the drawing of the call.
    func heard(at moment: Date) -> [Float] { lock.withLock { tracks.heard.at(moment) } }
    func said(at moment: Date) -> [Float] { lock.withLock { tracks.said.at(moment) } }

    /// Lowers the voice while it is not yet known whether the person is taking the word.
    func duck(_ on: Bool) { player.volume = on ? 0.5 : 1 }

    /// Turning the microphone on with voice processing takes the system up to two seconds, and off a quarter of one: here, one after the other, so the app goes on drawing.
    private static let setup = DispatchQueue(label: "carrier.call.audio", qos: .userInitiated)

    /// What the microphone hears, mono at 16 kHz, until `stop` or until the system changes the audio device.
    func start() async throws -> AsyncStream<[Float]> {
        try await withCheckedThrowingContinuation { done in Self.setup.async { done.resume(with: Result { try self.open() }) } }
    }

    private func open() throws -> AsyncStream<[Float]> {
        let input = engine.inputNode
        try input.setVoiceProcessingEnabled(true)
        input.voiceProcessingOtherAudioDuckingConfiguration = .init(enableAdvancedDucking: false, duckingLevel: .min)
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: voiceFormat)
        // voice processing refuses to start when the microphone and the speaker run at different rates (a 16 kHz webcam, 48 kHz speakers) unless both sides are asked for the same one
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
        engine.connect(engine.mainMixerNode, to: engine.outputNode, format: format)
        let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Self.heardRate, channels: 1, interleaved: false)!
        guard input.outputFormat(forBus: 0).channelCount > 0, let converter = CaptureConverter(from: format.sampleRate, to: target) else { throw DictationFailure(.noAudioInput) }
        let (stream, continuation) = AsyncStream<[Float]>.makeStream()
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
            guard let channel = buffer.floatChannelData?[0] else { return }
            let heard = CarrierCore.AudioBuffer(samples: Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))), sampleRate: format.sampleRate)
            // drawn from now on for as long as the block lasts: one block late, and even
            self?.lock.withLock { if let new = self?.heardBands.add(heard.samples) { self?.tracks.heard.add(new, from: Date()) } }
            guard self?.gives == true, let converted = converter.convert(heard), let samples = converted.floatChannelData?[0] else { return }
            continuation.yield(Array(UnsafeBufferPointer(start: samples, count: Int(converted.frameLength))))
        }
        engine.prepare()
        do { try engine.start() } catch {
            input.removeTap(onBus: 0)
            continuation.finish()
            throw DictationFailure(.microphoneCouldNotStart(error.localizedDescription))
        }
        player.play()
        self.continuation = continuation
        deviceWatch = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            // shortcut: a changed device ends the call; restart the engine on the new one if this leaves the prototype
            if self?.engine.isRunning == false { self?.continuation?.finish() }
        }
        return stream
    }

    /// Only the speaker, for the samples of the Calls page: the microphone stays off.
    func startSpeaker() async throws {
        try await withCheckedThrowingContinuation { done in Self.setup.async { done.resume(with: Result { try self.openSpeaker() }) } }
    }

    private func openSpeaker() throws {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: voiceFormat)
        try engine.start()
        player.play()
    }

    func play(_ samples: [Float]) {
        guard samples.isEmpty == false, engine.isRunning, let buffer = AVAudioPCMBuffer(pcmFormat: voiceFormat, frameCapacity: AVAudioFrameCount(samples.count)) else { return }
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        // out of the lock, which the microphone waits for: it is a whole sentence
        let new = saidBands.add(samples)
        lock.withLock {
            if waiting == 0 { startedPlaying = Date() }
            waiting += 1
            let starts = max(ends, Date())
            tracks.said.add(new, from: starts.addingTimeInterval(engine.outputNode.presentationLatency))
            ends = starts.addingTimeInterval(Double(samples.count) / Self.voiceRate)
        }
        player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            guard let self else { return }
            self.lock.withLock { self.waiting -= 1 }
        }
    }

    /// Drops what was still to be said.
    func hush() {
        guard engine.isRunning else { return }
        lock.withLock {
            ends = .distantPast
            tracks.said.clear()
        }
        player.stop()
        player.play()
    }

    func stop() { Self.setup.async { self.close() } }

    private func close() {
        if let deviceWatch { NotificationCenter.default.removeObserver(deviceWatch) }
        // naming the input of an engine that only plays would open the microphone
        if continuation != nil { engine.inputNode.removeTap(onBus: 0) }
        player.stop()
        engine.stop()
        continuation?.finish()
    }
}
