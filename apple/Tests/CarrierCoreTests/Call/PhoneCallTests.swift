import Foundation
import Testing
@testable import CarrierCore

@MainActor struct PhoneCallTests {
    private func notice(_ line: String) throws -> PhoneCall.Notice { try JSONDecoder().decode(PhoneCall.Notice.self, from: Data(line.utf8)) }

    @Test func readsWhatTheHostSays() throws {
        guard case .state(let state) = try notice(#"{"event":"state","phase":"speaking","words":"Habla","muted":false,"answeredAt":1798467817566,"caption":"Hola."}"#) else { return #expect(Bool(false)) }
        #expect(state.phase == "speaking" && state.caption == "Hola." && state.answeredAt == 1_798_467_817_566 && state.asks == nil)
        guard case .sound(let samples, let rate) = try notice(#"{"event":"sound","sound":"\#(AudioSound.encode([0.5, -0.5]))","rate":44100}"#) else { return #expect(Bool(false)) }
        #expect(samples.count == 2 && rate == 44_100)
        #expect(throws: (any Error).self) { try notice(#"{"event":"other"}"#) }
    }

    /// Against a running `carrier server`: `CARRIER_IT_PHONE_CALL` is its address (`ws://host:port`), `CARRIER_IT_PHONE_TOKEN` its token and `CARRIER_IT_PHONE_SOUND` raw 16-bit mono samples at 16 kHz to say. Nothing sounds.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CARRIER_IT_PHONE_CALL"] != nil), .timeLimit(.minutes(1)))
    func callsAHost() async throws {
        let environment = ProcessInfo.processInfo.environment
        let url = try #require(URL(string: environment["CARRIER_IT_PHONE_CALL"]!))
        let words = AudioSound.decode(try Data(contentsOf: URL(fileURLWithPath: environment["CARRIER_IT_PHONE_SOUND"]!)).base64EncodedString())
        let audio = SilentAudio()
        let call = PhoneCall(.remote(url, token: environment["CARRIER_IT_PHONE_TOKEN"] ?? "", service: .call), audio: audio)
        call.start(locale: Locale(identifier: "es_AR"))
        func waitFor(_ check: () -> Bool) async throws {
            while check() == false {
                try #require(call.problem == nil)
                try await Task.sleep(for: .milliseconds(50))
            }
        }
        try await waitFor { call.state.answeredAt != nil && call.state.phase == "listening" }
        let greeting = audio.played
        #expect(greeting > 0)
        audio.say(words)
        try await waitFor { call.state.phase == "speaking" }
        try await waitFor { audio.played > greeting }
        call.mute(true)
        try await waitFor { call.state.muted && call.state.phase == "muted" }
        let spoken = audio.played
        call.write("Responde solo: recibido.")
        try await waitFor { audio.played > spoken }
        call.hangUp()
        #expect(call.problem == nil)
    }
}

private final class SilentAudio: PhoneCallAudio, @unchecked Sendable {
    private let lock = NSLock()
    private var saying: [Float] = []
    private var count = 0
    private var microphone: Task<Void, Never>?
    var played: Int { lock.withLock { count } }
    func say(_ samples: [Float]) { lock.withLock { saying = samples } }

    func start() async throws -> AsyncStream<[Float]> {
        let (stream, out) = AsyncStream<[Float]>.makeStream()
        microphone = Task {
            while Task.isCancelled == false {
                let piece = self.lock.withLock {
                    let next = Array(self.saying.prefix(1600))
                    self.saying.removeFirst(next.count)
                    return next
                }
                out.yield(piece + [Float](repeating: 0, count: 1600 - piece.count))
                try? await Task.sleep(for: .milliseconds(100))
            }
            out.finish()
        }
        return stream
    }

    func play(_ samples: [Float], rate: Double) { lock.withLock { count += samples.count } }
    func hush() {}
    func duck(_ on: Bool) {}
    func stop() { microphone?.cancel() }
}
