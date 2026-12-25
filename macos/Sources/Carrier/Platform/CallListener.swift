import CarrierCore
import FluidAudio
import Foundation

/// Hears a call: finds where the person starts and stops talking (Silero) and writes what they said (Parakeet Ultra), all on this Mac.
actor CallListener {
    enum Event {
        /// Something like a voice: a word, a cough, a door.
        case began
        /// Half a second of voice or more, with what is understood of it so far.
        case talking(String)
        case nothing, said(String)
    }

    private let detector: VadManager
    private let writer: AsrManager
    private var state = VadStreamState.initial()
    private var pending: [Float] = []
    private var before: [Float] = []
    private var turn: [Float]?
    private var voiced = 0
    var language = "es"
    // shortcut: a fixed silence ends the turn, so a long pause to think cuts it; Smart Turn (intonation) if this leaves the prototype
    private let segmentation = VadSegmentationConfig(minSilenceDuration: 0.5)

    init() async throws {
        let (detector, models) = try await FluidAudioDownloader.online {
            (try await VadManager(config: VadConfig(defaultThreshold: 0.75), modelDirectory: callModelsFolder.appending(path: "vad")),
             try await AsrModels.downloadAndLoad(to: callModelsFolder.appending(path: Repo.parakeetUltra.folderName), version: .ultra))
        }
        self.detector = detector
        writer = AsrManager(models: models)
        _ = try await write([Float](repeating: 0, count: 16_000))
    }

    func write(_ samples: [Float]) async throws -> String {
        var decoder = try TdtDecoderState(decoderLayers: await writer.decoderLayerCount)
        return try await writer.transcribe(samples, decoderState: &decoder, language: language == "es" ? .spanish : .english).text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// `follows`: the voice sounds, so what the person says is written as they say it, to know whether they take the word.
    func hear(_ samples: [Float], follows: Bool = false) async throws -> [Event] {
        pending += samples
        var events: [Event] = []
        while pending.count >= VadManager.chunkSize {
            let chunk = Array(pending.prefix(VadManager.chunkSize))
            pending.removeFirst(VadManager.chunkSize)
            let result = try await detector.processStreamingChunk(chunk, state: state, config: segmentation)
            state = result.state
            if result.event?.isStart == true {
                (turn, voiced) = (before, 0)
                events.append(.began)
            }
            turn?.append(contentsOf: chunk)
            if let turn, result.probability >= 0.75 {
                voiced += 1
                if follows, voiced >= 2 { events.append(.talking(try await write(turn))) }
            }
            before = Array((before + chunk).suffix(VadManager.chunkSize * 2))
            if result.event?.isEnd == true, let said = turn {
                turn = nil
                let words = try await write(said)
                events.append(isMurmur(words) ? .nothing : .said(words))
            }
        }
        return events
    }

    func listen(in language: String) { self.language = language }

    /// Forgets a turn that was open (the microphone was muted).
    func reset() { (state, pending, before, turn) = (.initial(), [], [], nil) }
}
