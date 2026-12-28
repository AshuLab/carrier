import CarrierCore
import FluidAudio
import Foundation

/// The models of dictation that can hear a call: they know every language of a call and write a whole sentence at once. The first is the default.
let hearingModels = ["fluidaudio.parakeet-ultra", "fluidaudio.parakeet-tdt-v3"].compactMap { id in FluidAudioRecognizer.entries.first { $0.model.id == id }?.model }
    + AudioCatalog.callHearing

/// What hears a call: `CallListener` in this process, or the audio core.
protocol CallEars: AnyObject, Sendable {
    /// `follows`: the voice sounds, so what the person says is written as they say it.
    func hear(_ samples: [Float], follows: Bool) async throws -> [CallListener.Event]
    func listen(in language: CallLanguage) async
    func reset() async
}

/// Hears a call: finds where the person starts and stops talking (Silero) and writes what they said (one of `hearingModels`), all on this Mac.
actor CallListener: CallEars {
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
    var language = CallLanguage.es
    /// Moves when what was heard is forgotten, so a block that was being read then does not bring it back.
    private var age = 0
    // shortcut: a fixed silence ends the turn, so a long pause to think cuts it; Smart Turn (intonation) if people are cut
    // the detector reads 256 ms at a time and counts from the end of the first silent one: 0.25 is two of them, half a second
    private let segmentation = VadSegmentationConfig(minSilenceDuration: 0.25)
    /// The longest turn, in samples: a television talks without a pause.
    private static let longest = 60 * 16_000
    /// What is read again and again while the person talks over the voice: the last eight seconds.
    private static let recent = 8 * 16_000

    /// `model` is one that dictation downloads too, read from the same folder (`root`); the detector, of a few megabytes, is downloaded here the first time.
    init(_ model: SpeechModel = hearingModels[0], in root: URL = dictationModelsRoot()) async throws {
        guard let engine = FluidAudioRecognizer.engine(of: model), case .batch(let version, _) = engine else { throw DictationFailure(.notAFluidAudioModel(model.name)) }
        let models = try AsrModels.loadLocal(from: FluidAudioRecognizer.files(engine, in: ModelStore.folder(in: root, for: model)), version: version)
        let detector = try await FluidAudioDownloader.online {
            try await VadManager(config: VadConfig(defaultThreshold: 0.75), modelDirectory: callModelsFolder.appending(path: "vad"))
        }
        self.detector = detector
        writer = AsrManager(models: models)
        _ = try await write([Float](repeating: 0, count: 16_000))
    }

    func write(_ samples: [Float]) async throws -> String {
        var decoder = try TdtDecoderState(decoderLayers: await writer.decoderLayerCount)
        return try await writer.transcribe(samples, decoderState: &decoder, language: Language(rawValue: language.rawValue)).text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// `follows`: the voice sounds, so what the person says is written as they say it, to know whether they take the word.
    func hear(_ samples: [Float], follows: Bool = false) async throws -> [Event] {
        pending += samples
        let mine = age
        var events: [Event] = []
        while pending.count >= VadManager.chunkSize {
            let chunk = Array(pending.prefix(VadManager.chunkSize))
            pending.removeFirst(VadManager.chunkSize)
            let result = try await detector.processStreamingChunk(chunk, state: state, config: segmentation)
            guard mine == age else { return [] }
            state = result.state
            if result.event?.isStart == true {
                (turn, voiced) = (before, 0)
                events.append(.began)
            }
            turn?.append(contentsOf: chunk)
            if let turn, result.probability >= 0.75 {
                voiced += 1
                if follows, voiced >= 2 { events.append(.talking(try await write(Array(turn.suffix(Self.recent))))) }
            }
            guard mine == age else { return [] }
            before = Array((before + chunk).suffix(VadManager.chunkSize * 2))
            if let said = turn, result.event?.isEnd == true || said.count >= Self.longest {
                (turn, state) = (nil, result.event?.isEnd == true ? state : .initial())
                let words = try await write(said)
                guard mine == age else { return [] }
                events.append(isMurmur(words, in: language) ? .nothing : .said(words))
            }
        }
        return events
    }

    func listen(in language: CallLanguage) { self.language = language }

    /// Forgets a turn that was open: the microphone was muted, or another call begins.
    func reset() { (state, pending, before, turn, age) = (.initial(), [], [], nil, age + 1) }
}
