import AVFoundation
import CarrierCore
import os

/// The microphone and the speaker of a call on one engine with Apple's voice processing, which takes the voice that sounds here out of what the microphone hears.
final class CallSound: PhoneCallAudio, @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    /// Everything of the engine happens here, one thing after another.
    private let queue = DispatchQueue(label: "carrier.call.sound", qos: .userInitiated)
    private var continuation: AsyncStream<[Float]>.Continuation?
    private var watches: [NSObjectProtocol] = []
    private var voice: AVAudioFormat?
    private var closed = false
    private let levels = OSAllocatedUnfairLock(initialState: (heard: Float(0), said: Float(0)))

    /// How loud each voice is now, from 0 to 1.
    var level: (heard: Float, said: Float) { levels.withLock { $0 } }

    /// From -50 dB, a quiet room, to -10 dB, a voice close to the microphone.
    private static func loudness(_ buffer: AVAudioPCMBuffer) -> Float {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        let power = UnsafeBufferPointer(start: samples, count: Int(buffer.frameLength)).reduce(Float(0)) { $0 + $1 * $1 } / Float(buffer.frameLength)
        return min(1, max(0, (10 * log10(max(power, 1e-9)) + 50) / 40))
    }

    func start() async throws -> AsyncStream<[Float]> {
        guard await AVAudioApplication.requestRecordPermission() else { throw DictationFailure(.microphoneBlocked) }
        return try await withCheckedThrowingContinuation { done in queue.async { done.resume(with: Result { try self.open() }) } }
    }

    private func open() throws -> AsyncStream<[Float]> {
        let (stream, continuation) = AsyncStream<[Float]>.makeStream()
        guard closed == false else {
            continuation.finish()
            return stream
        }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetoothHFP])
        try session.setActive(true)
        try engine.inputNode.setVoiceProcessingEnabled(true)
        engine.attach(player)
        self.continuation = continuation
        try connect()
        let center = NotificationCenter.default
        watches = [
            // the headphones came or went
            center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in self?.queue.async { self?.reconnect() } },
            // a phone call or another app took the sound
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { [weak self] note in
                guard note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue else { return }
                self?.stop()
            },
        ]
        return stream
    }

    private func connect() throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0, let continuation,
              let mono = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 1),
              let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: mono, to: target) else { throw DictationFailure(.noAudioInput) }
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [levels] buffer, _ in
            let loudness = Self.loudness(buffer)
            levels.withLock { $0.heard = loudness }
            // voice processing can give several channels: the first one is the voice
            guard let heard = buffer.floatChannelData?[0], let piece = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: buffer.frameLength),
                  let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: AVAudioFrameCount(Double(buffer.frameLength) * 16_000 / mono.sampleRate) + 16) else { return }
            piece.floatChannelData![0].update(from: heard, count: Int(buffer.frameLength))
            piece.frameLength = buffer.frameLength
            nonisolated(unsafe) var given: AVAudioPCMBuffer? = piece
            converter.convert(to: out, error: nil) { _, status in
                status.pointee = given == nil ? .noDataNow : .haveData
                defer { given = nil }
                return given
            }
            if out.frameLength > 0 { continuation.yield(Array(UnsafeBufferPointer(start: out.floatChannelData![0], count: Int(out.frameLength)))) }
        }
        engine.mainMixerNode.removeTap(onBus: 0)
        engine.mainMixerNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { [levels] buffer, _ in
            let loudness = Self.loudness(buffer)
            levels.withLock { $0.said = loudness }
        }
        if let voice { engine.connect(player, to: engine.mainMixerNode, format: voice) }
        engine.prepare()
        try engine.start()
        if voice != nil { player.play() }
    }

    private func reconnect() {
        guard closed == false, engine.isRunning == false else { return }
        do { try connect() } catch { close() }
    }

    func play(_ samples: [Float], rate: Double) {
        queue.async { [self] in
            guard closed == false, engine.isRunning, samples.isEmpty == false else { return }
            if voice?.sampleRate != rate {
                voice = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)
                engine.connect(player, to: engine.mainMixerNode, format: voice)
                player.play()
            }
            guard let voice, let buffer = AVAudioPCMBuffer(pcmFormat: voice, frameCapacity: AVAudioFrameCount(samples.count)) else { return }
            samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
            buffer.frameLength = AVAudioFrameCount(samples.count)
            player.scheduleBuffer(buffer)
        }
    }

    func hush() {
        queue.async { [self] in
            guard closed == false, engine.isRunning, voice != nil else { return }
            player.stop()
            player.play()
        }
    }

    func duck(_ on: Bool) { queue.async { [self] in player.volume = on ? 0.5 : 1 } }

    func stop() { queue.async { self.close() } }

    private func close() {
        guard closed == false else { return }
        closed = true
        watches.forEach(NotificationCenter.default.removeObserver)
        if continuation != nil {
            engine.inputNode.removeTap(onBus: 0)
            engine.mainMixerNode.removeTap(onBus: 0)
            if voice != nil { player.stop() }
            engine.stop()
        }
        continuation?.finish()
        // what sounded before the call may go on
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
