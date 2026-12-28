import CarrierCore
import FluidAudio
import Foundation
import TTSKit

/// The voices of a call and what finds when a person talks: a cache of the app, so a throwaway Carrier folder does not download them again.
let callModelsFolder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "dev.ashulab.carrier/call-models")

/// What a voice model has on disk, each deleted by itself: the names are the ones the libraries give their folders.
extension CallVoiceModel {
    /// Kokoro is one for all its languages: they share most of its files.
    private var folders: [String] {
        switch self {
        case .kokoro: ["kokoro", "kokoro-82m-coreml"]
        case .qwen: ["models"]
        case .supertonic: [AudioCatalog.speakingID]
        }
    }

    /// Supertonic is the audio core's, in its folder; the core deletes it.
    private var root: URL { self == .supertonic ? audioModelsRoot() : callModelsFolder }

    /// Whether anything of it is on disk, a download left halfway too.
    func exists(in root: URL? = nil) -> Bool {
        let root = root ?? self.root
        return folders.contains { FileManager.default.fileExists(atPath: root.appending(path: $0).path) }
    }

    /// What it takes on disk.
    func bytes(in root: URL? = nil) -> Int64 {
        let root = root ?? self.root
        let files = folders.flatMap { FileManager.default.enumerator(at: root.appending(path: $0), includingPropertiesForKeys: [.totalFileAllocatedSizeKey])?.compactMap { $0 as? URL } ?? [] }
        return files.reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.totalFileAllocatedSizeKey]))?.totalFileAllocatedSize ?? 0) }
    }

    /// The marks go first: one half deleted is not taken for a whole one.
    func delete(in root: URL = callModelsFolder) throws {
        let marks = try FileManager.default.contentsOfDirectory(atPath: root.path).filter { $0.hasPrefix("ready-\(rawValue)") }
        for name in marks + folders {
            let file = root.appending(path: name)
            if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
        }
    }
}

/// Up to 0.42.0 a call kept a Parakeet Ultra of its own: it becomes dictation's, or goes when dictation has one.
func shareOldEars(from old: URL = callModelsFolder, to root: URL = dictationModelsRoot()) throws {
    let files = FileManager.default
    let (mark, model) = (old.appending(path: "ready-ears"), old.appending(path: "parakeet-ultra"))
    guard files.fileExists(atPath: model.path) else { return }
    let ultra = hearingModels[0]
    let folder = ModelStore.folder(in: root, for: ultra)
    if files.fileExists(atPath: mark.path), files.fileExists(atPath: folder.path) == false, let engine = FluidAudioRecognizer.engine(of: ultra) {
        let place = FluidAudioRecognizer.files(engine, in: folder)
        try files.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
        try files.moveItem(at: model, to: place)
        try Data().write(to: folder.appending(path: ModelStore.marker))
    } else {
        try files.removeItem(at: model)
    }
    try? files.removeItem(at: mark)
}

/// The models that can make the voice of a call, all of them on this Mac.
enum CallVoiceModel: String, CaseIterable, Sendable {
    // the first one is the default: it loads and answers much faster
    case kokoro, qwen
    /// Run by the audio core, on the processor.
    case supertonic = "carrier.supertonic-3"

    struct Voice: Identifiable, Equatable, Sendable {
        let id: String
        let name: String
        let female: Bool
        let trait: Copy.CallsVoiceTrait
    }

    var name: String {
        switch self {
        case .qwen: "Qwen3"
        case .kokoro: "Kokoro"
        case .supertonic: AudioCatalog.speakingName
        }
    }

    /// About what it downloads.
    var download: Int64 {
        switch self {
        case .kokoro: 90_000_000
        case .qwen: 1_000_000_000
        case .supertonic: AudioCatalog.speakingBytes
        }
    }
    /// Who converted it for the Mac, or who runs it.
    var maker: String {
        switch self {
        case .kokoro: "FluidAudio"
        case .qwen: "Argmax"
        case .supertonic: RecognizerID.carrier.title()
        }
    }
    var licence: String { self == .supertonic ? AudioCatalog.speakingLicence : "Apache-2.0" }
    var card: URL {
        switch self {
        case .kokoro: URL(string: "https://huggingface.co/FluidInference/kokoro-82m-coreml")!
        case .qwen: URL(string: "https://huggingface.co/Qwen/Qwen3-TTS-12Hz-0.6B-CustomVoice")!
        case .supertonic: AudioCatalog.speakingCard
        }
    }

    var languages: [CallLanguage] { self == .kokoro ? [.es, .en, .fr] : CallLanguage.allCases }

    /// The language it is held in with this model, from the one saved in Settings.
    func language(_ saved: String) -> CallLanguage { callLanguage(saved: saved, among: languages) }

    /// The voices to choose from in a language; the first is the one used when none of these is chosen.
    func voices(_ language: CallLanguage) -> [Voice] {
        switch self {
        case .supertonic:
            return AudioCatalog.voices.map { Voice(id: $0.id, name: $0.name, female: $0.female, trait: callVoiceTrait($0.trait)) }
        case .qwen:
            func voice(_ speaker: Qwen3Speaker, _ female: Bool, _ trait: Copy.CallsVoiceTrait) -> Voice { Voice(id: speaker.rawValue, name: speaker.displayName, female: female, trait: trait) }
            return [
                voice(.serena, true, .gentle), voice(.vivian, true, .bright), voice(.sohee, true, .warm), voice(.onoAnna, true, .playful),
                voice(.ryan, false, .dynamic), voice(.aiden, false, .clear), voice(.eric, false, .husky), voice(.dylan, false, .youthful), voice(.uncleFu, false, .mellow),
            ]
        case .kokoro:
            return switch language {
            case .es: [Voice(id: "ef_dora", name: "Dora", female: true, trait: .other), Voice(id: "em_alex", name: "Alex", female: false, trait: .other), Voice(id: "em_santa", name: "Santa", female: false, trait: .other)]
            case .fr: [Voice(id: "ff_siwis", name: "Siwis", female: true, trait: .other)]
            case .en, .de, .it, .pt, .ru: [
                    Voice(id: "af_heart", name: "Heart", female: true, trait: .american), Voice(id: "bf_emma", name: "Emma", female: true, trait: .british),
                    Voice(id: "am_michael", name: "Michael", female: false, trait: .american), Voice(id: "bm_george", name: "George", female: false, trait: .british),
                ]
            }
        }
    }

    /// The chosen voice, or the first one when it belongs to another model or language.
    func voice(_ saved: String, language: CallLanguage) -> Voice {
        let voices = voices(language)
        return voices.first { $0.id == saved } ?? voices[0]
    }
}

private extension CallLanguage {
    var qwen: Qwen3Language {
        switch self {
        case .es: .spanish
        case .en: .english
        case .fr: .french
        case .de: .german
        case .it: .italian
        case .pt: .portuguese
        case .ru: .russian
        }
    }
}

/// A voice of a call, loaded: words in, 24 kHz mono audio out as it is made.
struct CallVoice: @unchecked Sendable {
    /// What is loaded: Qwen speaks every language with one load and has none, Kokoro needs one for each.
    struct Choice: Hashable, Sendable {
        let model: CallVoiceModel
        let language: CallLanguage?
    }

    private enum Engine {
        case qwen(TTSKit)
        case kokoro(KokoroAneManager)
        case carrier(CarrierMouth)
    }

    let choice: Choice
    private let engine: Engine
    /// The samples of a sentence made before it starts to sound: Qwen is made about as fast as it is said (0.8 to 1.1 times on an M2 Max), and without them it breaks up.
    var headStart: Int { choice.model == .qwen ? Int(0.6 * CallAudio.voiceRate) : 0 }

    /// `speaker` and `speaks` are the voice and the language it will be used in: its first sentence, made here, gets both ready (Qwen only: a voice of Kokoro may still have to be downloaded).
    /// `downloaded` is told how much of the model is on disk, from 0 to 1, and 1 when it starts to load.
    init(_ choice: Choice, speaker: String = "", speaks: CallLanguage = .es, downloaded: @escaping @Sendable (Double) -> Void = { _ in }) async throws {
        self.choice = choice
        switch choice.model {
        case .supertonic:
            engine = .carrier(try await CarrierMouth(connect: connectAudioCore, downloaded: downloaded))
        case .qwen:
            // the library alone would leave the tokenizer in the person's Documents
            let tokenizer = Qwen3TTSConstants.defaultTokenizerRepo
            let config = TTSKitConfig(model: .qwen3TTS_0_6b, downloadBase: callModelsFolder, tokenizerFolder: callModelsFolder.appending(path: "models/\(tokenizer)"), verbose: false)
            config.modelFolder = try await TTSKit.download(config: config) { downloaded(min(0.99, $0.fractionCompleted)) }
            if FileManager.default.fileExists(atPath: config.tokenizerFolder!.appending(path: "tokenizer.json").path) == false {
                _ = try await AutoTokenizerWrapper.from(pretrained: tokenizer, hubApi: HubApiWrapper(downloadBase: callModelsFolder, hfToken: WhisperKitRecognizer.noToken, endpoint: WhisperKitRecognizer.hub))
            }
            downloaded(1)
            engine = .qwen(try await TTSKit(config))
        case .kokoro:
            let variant: KokoroAneVariant = switch choice.language {
            case .es: .spanish
            case .fr: .french
            case .en, .de, .it, .pt, .ru, nil: .english
            }
            _ = try await FluidAudioDownloader.online {
                try await KokoroAneResourceDownloader.ensureModels(variant: variant, directory: callModelsFolder) { downloaded(min(0.99, $0.fractionCompleted)) }
            }
            downloaded(1)
            let manager = KokoroAneManager(variant: variant, directory: callModelsFolder)
            try await FluidAudioDownloader.online { try await manager.initialize() }
            engine = .kokoro(manager)
        }
        // the first sentence is much slower than the rest
        for try await _ in try await say(speaks.phrases.hello, voice: choice.model == .kokoro ? "" : speaker, language: speaks) {}
    }

    /// `language` is only for Qwen and Supertonic, which take it with each sentence.
    func say(_ text: String, voice: String, language: CallLanguage? = nil) async throws -> AsyncThrowingStream<[Float], Error> {
        let (stream, out) = AsyncThrowingStream<[Float], Error>.makeStream()
        let language = (choice.model == .kokoro ? choice.language : language ?? choice.language) ?? .en
        let voice = choice.model.voice(voice, language: language).id
        let work = Task {
            do {
                switch engine {
                case .carrier(let mouth):
                    try await mouth.say(text, voice: voice, language: language, into: out)
                case .qwen(let kit):
                    // one worker: with more, the audio comes only when all of it is made
                    _ = try await kit.generate(text: text, voice: voice, language: language.qwen.rawValue, options: GenerationOptions(concurrentWorkerCount: 1)) { progress in
                        out.yield(progress.audio)
                        return Task.isCancelled == false
                    }
                case .kokoro(let manager):
                    // a voice said for the first time is downloaded then
                    out.yield(try await FluidAudioDownloader.online { try await manager.synthesizeDetailed(text: text, voice: voice) }.samples)
                }
                out.finish()
            } catch { out.finish(throwing: error) }
        }
        out.onTermination = { _ in work.cancel() }
        return stream
    }
}
