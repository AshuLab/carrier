import AVFoundation
import CarrierCore
import Foundation

/// A voice of a call over the audio core, at the rate a call plays.
actor CarrierMouth {
    /// The longest text the core takes at once (`longestText`), which counts UTF-16 units.
    private static let longest = 1_000
    private var connection: AudioConnection
    private let connect: ConnectAudioCore
    private let model = AudioCatalog.speakingID

    /// Downloads the model when it is not there; `downloaded` is told how much of it is, from 0 to 1.
    init(connect: @escaping ConnectAudioCore, downloaded: @escaping @Sendable (Double) -> Void) async throws {
        self.connect = connect
        do {
            connection = try await connect()
            if AudioCatalog.isThere(model, hears: false, in: audioModelsRoot()) == false {
                try await connection.download(model) { downloaded(min(0.99, $0)) }
            }
            downloaded(1)
            try await connection.prepare(model)
        } catch {
            throw DictationFailure.audioCore(error)
        }
    }

    deinit { connection.close() }

    func say(_ text: String, voice: String, language: CallLanguage, into out: AsyncThrowingStream<[Float], Error>.Continuation) async throws {
        let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: CallAudio.voiceRate, channels: 1, interleaved: false)!
        let converting = Converting(to: target)
        // one that went away is opened again, since the voice is kept from call to call
        if await connection.isOpen() == false {
            connection = try await connect()
            try await connection.prepare(model)
        }
        let connection = connection, model = model
        var rest = Substring(text)
        while rest.isEmpty == false {
            try Task.checkCancellation()
            let piece = String(rest.prefix(Self.longest)), utterance = UUID().uuidString
            rest = rest.dropFirst(piece.count)
            try await withTaskCancellationHandler {
                try await connection.speak(utterance, model: model, voice: voice, language: language.rawValue, text: piece) { samples, rate in
                    if let converted = converting.convert(samples, at: rate) { out.yield(converted) }
                }
            } onCancel: {
                Task { try? await connection.hush(utterance) }
            }
        }
    }

    /// Only the connection's notices use it, one at a time.
    private final class Converting: @unchecked Sendable {
        private let target: AVAudioFormat
        private var converter: CaptureConverter?

        init(to target: AVAudioFormat) { self.target = target }

        func convert(_ samples: [Float], at rate: Double) -> [Float]? {
            if converter == nil { converter = CaptureConverter(from: rate, to: target) }
            guard let out = converter?.convert(CarrierCore.AudioBuffer(samples: samples, sampleRate: rate)), let channel = out.floatChannelData?[0] else { return nil }
            return Array(UnsafeBufferPointer(start: channel, count: Int(out.frameLength)))
        }
    }
}
