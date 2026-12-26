import AVFoundation
import AppKit
import CarrierCore

/// What macOS lets Carrier do with the microphone: its state, and the question the first click asks.
struct MicrophoneAccess {
    var status: () -> MicrophonePermission
    var request: () async -> Bool

    static let system = MicrophoneAccess(
        status: {
            switch AVCaptureDevice.authorizationStatus(for: .audio) {
            case .authorized: .allowed
            case .notDetermined: .notAsked
            default: .denied
            }
        },
        request: { await AVCaptureDevice.requestAccess(for: .audio) }
    )

    static let allowed = MicrophoneAccess(status: { .allowed }, request: { true })

    static func openSystemSettings() {
        if let url = URL(string: MicrophoneBlockedPopover.settingsURL) { NSWorkspace.shared.open(url) }
    }
}

/// The audio capture over the system's microphone: gives its mono buffers to the recognizer and the levels, about thirty times a second,
/// to `onLevel`. The audio lives in memory only: `stop` takes the tap off and ends the stream, and nothing is written anywhere. When the system
/// changes the input while it listens (AirPods plugged, a USB microphone pulled) the engine stops and the tap goes quiet for good, so the capture
/// stops itself: the stream ends, the dictation keeps what was heard and the person starts it again on the new microphone.
final class MicrophoneCapture: AudioCapture, @unchecked Sendable {
    private let lock = NSLock()
    private var engine: AVAudioEngine?
    private var continuation: AsyncStream<CarrierCore.AudioBuffer>.Continuation?
    private var deviceWatches: [NSObjectProtocol] = []
    var onLevel: (@Sendable (VoiceLevels) -> Void)?
    private let use: AudioUse

    init(use: AudioUse = .dictation) { self.use = use }

    func start() throws -> AsyncStream<CarrierCore.AudioBuffer> {
        stop()
        let engine = AVAudioEngine()
        let picked = AudioHardware.picked(.input, for: use)
        // before anything asks the engine for a format: once it has one, another microphone gives nothing
        if let picked {
            do { try AudioHardware.use(picked.id, on: engine.inputNode.audioUnit) } catch { throw DictationFailure(.microphoneCouldNotStart(error.localizedDescription)) }
        }
        // the output side goes on saying the rate of the system's microphone, and a tap at that rate hears nothing
        let format = picked == nil ? engine.inputNode.outputFormat(forBus: 0) : engine.inputNode.inputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw DictationFailure(.noAudioInput) }
        let (stream, continuation) = AsyncStream<CarrierCore.AudioBuffer>.makeStream()
        var meter = LevelMeter()
        let onLevel = onLevel
        let rate = format.sampleRate
        engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
            guard let channel = buffer.floatChannelData?[0] else { return }
            let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
            let heard = CarrierCore.AudioBuffer(samples: samples, sampleRate: rate)
            continuation.yield(heard)
            if let level = meter.add(heard) { onLevel?(level) }
        }
        do { try engine.start() } catch {
            engine.inputNode.removeTap(onBus: 0)
            continuation.finish()
            throw DictationFailure(.microphoneCouldNotStart(error.localizedDescription))
        }
        // the engine's configuration changes when the input device does, which stops it, and also when it is put on a picked one, which does not;
        // queue nil runs it on the posting thread, as `stop` is safe from any
        AudioHardware.watch()
        let watches = [
            NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self, weak engine] _ in
                if engine?.isRunning != true { self?.stop() }
            },
            NotificationCenter.default.addObserver(forName: AudioHardware.changed, object: nil, queue: nil) { [weak self] _ in
                if let picked, AudioHardware.read().inputs.contains(picked) == false { self?.stop() }
            },
        ]
        lock.withLock {
            self.engine = engine
            self.continuation = continuation
            deviceWatches = watches
        }
        return stream
    }

    func stop() {
        let (engine, continuation, watches) = lock.withLock { () -> (AVAudioEngine?, AsyncStream<CarrierCore.AudioBuffer>.Continuation?, [NSObjectProtocol]) in
            defer { (self.engine, self.continuation, deviceWatches) = (nil, nil, []) }
            return (self.engine, self.continuation, deviceWatches)
        }
        guard let engine else { return }
        watches.forEach(NotificationCenter.default.removeObserver)
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        continuation?.finish()
        onLevel?(.silence)
    }
}
