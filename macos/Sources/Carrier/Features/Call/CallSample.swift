import CarrierCore
import Foundation
import Observation

/// Says a phrase in a voice, for the Calls page.
@MainActor @Observable final class CallSample {
    static let shared = CallSample()
    /// The voice that sounds, or that is being made.
    private(set) var voice: String?
    private(set) var sounding = false
    @ObservationIgnored private var work: Task<Void, Error>?
    @ObservationIgnored private var audio: CallAudio?

    func sound(at moment: Date) -> VoiceSound { VoiceSound(bands: audio?.said(at: moment) ?? VoiceTrack.silence, agent: true) }

    /// Asked again for the one that sounds, stops it.
    func play(_ id: String, language: String) async throws {
        let again = voice == id
        stop()
        if again { return }
        voice = id
        let work = Task { try await say(id, language) }
        self.work = work
        let result = await work.result
        // stopped, or another one took its place
        if work.isCancelled { return }
        stop()
        try result.get()
    }

    func stop() {
        work?.cancel()
        audio?.stop()
        (work, audio, voice, sounding) = (nil, nil, nil, false)
    }

    private func say(_ id: String, _ language: String) async throws {
        let mouth = try await CallModels.shared.mouth(language)
        try Task.checkCancellation()
        let audio = CallAudio()
        self.audio = audio
        try await audio.startSpeaker()
        try Task.checkCancellation()
        var (held, headStart) = ([Float](), mouth.headStart)
        let phrase = Copy.callsSaySample(name: mouth.choice.model.voice(id, language: language).name, bundle: Copy.bundle(language), locale: Locale(identifier: language))
        for try await samples in try await mouth.say(phrase, voice: id, language: language) {
            try Task.checkCancellation()
            held += samples
            guard held.count >= headStart else { continue }
            audio.play(held)
            (held, headStart, sounding) = ([], 0, true)
        }
        try Task.checkCancellation()
        audio.play(held)
        sounding = true
        while audio.playingFor != nil { try await Task.sleep(for: .milliseconds(50)) }
    }
}
