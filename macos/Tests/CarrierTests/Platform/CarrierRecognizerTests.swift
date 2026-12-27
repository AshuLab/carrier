import AVFoundation
import CarrierCore
import Foundation
import Testing
@testable import Carrier

/// Against a real `carrier audio-host` already running on the folder of `CARRIER_HOME`, with its models: `CARRIER_IT_AUDIO` is a WAV file with speech.
private let speech = ProcessInfo.processInfo.environment["CARRIER_IT_AUDIO"]

private let running: ConnectAudioCore = { try await AudioConnection.open(path: CarrierPlaces().audioSocket) }

private func samples(of path: String) throws -> CarrierCore.AudioBuffer {
    let file = try AVAudioFile(forReading: URL(fileURLWithPath: path), commonFormat: .pcmFormatFloat32, interleaved: false)
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
    try file.read(into: buffer)
    let channel = try #require(buffer.floatChannelData?[0])
    return CarrierCore.AudioBuffer(samples: Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))), sampleRate: file.processingFormat.sampleRate)
}

@Test(.enabled(if: speech != nil))
func theAudioCoreDictatesHearsACallAndSpeaks() async throws {
    let heard = try samples(of: speech!)
    let recognizer = CarrierRecognizer(connect: running)
    try await recognizer.prepare(AudioCatalog.hearing[0])
    let (audio, out) = AsyncStream<CarrierCore.AudioBuffer>.makeStream()
    for at in stride(from: 0, to: heard.samples.count, by: 2_048) {
        out.yield(CarrierCore.AudioBuffer(samples: Array(heard.samples[at..<min(at + 2_048, heard.samples.count)]), sampleRate: heard.sampleRate))
    }
    out.finish()
    var events: [DictationEvent] = []
    for await event in recognizer.recognize(audio) { events.append(event) }
    await recognizer.release()
    print("AUDIO dictated: \(events)")
    guard case .final(let text) = events.last else { return #expect(Bool(false), "\(events)") }
    #expect(text.localizedCaseInsensitiveContains("listo"))

    let ears = try await CarrierCallEars(AudioCatalog.callHearing[0], connect: running)
    let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!
    let converted = try #require(CaptureConverter(from: heard.sampleRate, to: target)?.convert(heard))
    let mono = Array(UnsafeBufferPointer(start: converted.floatChannelData![0], count: Int(converted.frameLength))) + [Float](repeating: 0, count: 32_000)
    var turn: [CallListener.Event] = []
    for at in stride(from: 0, to: mono.count, by: 683) { turn += try await ears.hear(Array(mono[at..<min(at + 683, mono.count)]), follows: false) }
    let start = Date()
    func said() -> Bool { turn.contains { if case .said = $0 { true } else { false } } }
    while said() == false, Date().timeIntervalSince(start) < 30 {
        try await Task.sleep(for: .milliseconds(100))
        turn += try await ears.hear([Float](repeating: 0, count: 683), follows: false)
    }
    print("AUDIO call: \(turn)")
    #expect(said())

    let mouth = try await CarrierMouth(connect: running) { _ in }
    let (spoken, into) = AsyncThrowingStream<[Float], Error>.makeStream()
    try await mouth.say("Listo, ya terminé.", voice: "f1", language: "es", into: into)
    into.finish()
    var made = 0
    for try await piece in spoken { made += piece.count }
    print("AUDIO spoke \(Double(made) / CallAudio.voiceRate) s")
    #expect(made > Int(CallAudio.voiceRate / 2))
}
