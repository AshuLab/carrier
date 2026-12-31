import CarrierCore
import Foundation
import Observation

/// What went wrong in a call, for the app's log: never what was said.
func callLog(_ what: String) { FileHandle.standardError.write(Data("carrier: call: \(what)\n".utf8)) }

/// The models of a call: each loaded once, let go after some minutes with no use, and how far each is from being ready.
@MainActor @Observable final class CallModels {
    enum State: Equatable {
        case absent, downloading(Double), activating(Loading), ready, onDisk, failed(String)
    }

    /// A model being loaded. The libraries do not say how far they are: the part is reckoned from what it took the last time, and slows down rather than arrive before the model does.
    struct Loading: Equatable {
        let began: Date
        let takes: Double

        func part(at now: Date) -> Double {
            let done = max(0, now.timeIntervalSince(began)) / takes
            return done < 0.8 ? done : 1 - 0.2 * exp(-(done - 0.8) / 0.2 * 0.5)
        }
    }

    static let shared = CallModels()
    @ObservationIgnored private var listener: (model: String, load: Task<any CallEars, Error>)?
    @ObservationIgnored private var voice: (choice: CallVoice.Choice, load: Task<CallVoice, Error>)?
    /// Only of the ones being got ready, ready or failed; the rest is read from the disk.
    @ObservationIgnored private var loadBegan: [CallVoice.Choice: Date] = [:]
    private var states: [CallVoice.Choice: State] = [:]

    func state(_ model: CallVoiceModel, _ language: CallLanguage) -> State {
        _ = deleted
        let choice = Self.choice(model, language)
        return states[choice] ?? (Self.there(choice) ? .onDisk : .absent)
    }

    private var loading = 0
    /// Moves when a model is deleted: the rest is read from the disk, which nothing observes.
    private var deleted = 0

    /// The one that hears is dictation's, with the state and the files it has there.
    private var store: ModelStore { DictationController.shared.store }
    static var ear: SpeechModel { hearingModels.first { $0.id == AppPreferences().value(Preference.callListeningModel) } ?? hearingModels[0] }
    private var hears: Bool { store.state(of: Self.ear) == .downloaded }

    /// Nothing is deleted under a call, or while a model is being downloaded or loaded.
    var busy: Bool { loading > 0 || CallController.shared.active }
    func canDelete(_ model: CallVoiceModel) -> Bool {
        _ = deleted
        return model.exists()
    }

    /// Whether it has loaded once, in any language, which a download left halfway has not.
    func hasLoaded(_ model: CallVoiceModel) -> Bool {
        _ = deleted
        let languages: [CallLanguage?] = [nil] + CallLanguage.allCases.map { $0 }
        return languages.contains { Self.there(.init(model: model, language: $0)) }
    }

    /// Frees what a voice takes; the call that needs it again downloads it.
    func delete(_ model: CallVoiceModel) async throws {
        guard busy == false else { return }
        CallSample.shared.stop()
        release()
        states = [:]
        defer { deleted += 1 }
        guard model == .supertonic else { return try model.delete() }
        do {
            let core = try await connectAudioCore()
            defer { core.close() }
            try await core.delete(AudioCatalog.speakingID)
            // the time it took is of the one that is gone
            try? FileManager.default.removeItem(at: Self.mark(.init(model: model, language: nil)))
        } catch {
            throw DictationFailure.audioCore(error)
        }
    }

    /// The same for one that hears, which dictation loses too; the one dictation uses stays.
    func delete(_ model: SpeechModel) {
        guard busy == false else { return }
        release()
        if store.delete(model.id) { forget(model.id) }
    }

    /// Dictation deleted its files: the next call downloads it instead of hearing with the copy in memory.
    func forget(_ id: String) {
        if listener?.model == id { listener = nil }
        if unloaded?.model == id { unloaded = nil }
    }

    @ObservationIgnored private var idle: Task<Void, Never>?

    /// How much of what a call still lacks is downloaded, by the one that has the most left; nil when nothing is being downloaded.
    func downloading(_ language: CallLanguage, of model: CallVoiceModel? = nil) -> Double? {
        let voice: Double? = if case .downloading(let part) = state(model ?? Self.chosen, language) { part } else { nil }
        let ears: Double? = if case .downloading(let part) = store.state(of: Self.ear) { part } else { nil }
        return [voice, ears].compactMap(\.self).min()
    }

    /// Whether a call can start with nothing to download.
    func onDisk(_ language: CallLanguage, of model: CallVoiceModel? = nil) -> Bool { hears && Self.there(Self.choice(model ?? Self.chosen, language)) }

    /// A model a call still has to download, and about how much it is.
    struct Missing: Equatable, Identifiable {
        let name: String
        let hears: Bool
        let bytes: Int64
        var id: String { name }
    }

    /// What a call would start to download now: not what is on its way, whoever asked for it.
    func missing(_ language: CallLanguage) -> [Missing] {
        let voice = switch state(Self.chosen, language) {
        case .absent: true
        case .failed: Self.there(Self.choice(Self.chosen, language)) == false
        case .downloading, .activating, .ready, .onDisk: false
        }
        let ears = switch store.state(of: Self.ear) {
        case .notDownloaded, .failed: true
        case .downloading, .downloaded: false
        }
        return (ears ? [Missing(name: Self.ear.name, hears: true, bytes: Self.ear.bytes ?? 0)] : [])
            + (voice ? [Missing(name: Self.chosen.name, hears: false, bytes: Self.chosen.download)] : [])
    }

    /// Why the last download or load of what a call uses failed.
    func failure(_ language: CallLanguage) -> String? {
        if case .failed(let cause) = state(Self.chosen, language) { return cause }
        if case .failed(let cause) = store.state(of: Self.ear) { return cause }
        return earFailure(Self.ear.id)
    }

    /// Why one that hears could not be loaded, when it is downloaded: dictation's table says only how its download went.
    func earFailure(_ id: String) -> String? { unloaded?.model == id ? unloaded?.cause : nil }
    private var unloaded: (model: String, cause: String)?

    /// Loads what a call needs before it is asked for, never downloading it.
    func warm(_ language: CallLanguage) async {
        guard onDisk(language) else { return }
        async let ears = try? ears()
        async let mouth = try? mouth(language)
        _ = await (ears, mouth)
    }

    /// Downloads and loads the chosen voice and the ears, so the first call does not wait for them.
    func fetch(_ language: CallLanguage) async {
        async let ears = try? ears()
        async let mouth = try? mouth(language)
        _ = await (ears, mouth)
    }

    /// The models take hundreds of megabytes: they are let go five minutes after the last use.
    func used() {
        idle?.cancel()
        idle = Task {
            repeat {
                try? await Task.sleep(for: .seconds(300))
                if Task.isCancelled { return }
            } while loading > 0 || CallController.shared.active || CallSample.shared.voice != nil
            release()
        }
    }

    func release() {
        (listener, voice) = (nil, nil)
        states = states.filter { if case .ready = $0.value { false } else { true } }
    }

    func ears() async throws -> any CallEars {
        used()
        loading += 1
        defer { loading -= 1 }
        let model = Self.ear
        if let listener, listener.model == model.id { return try await listener.load.value }
        let load = Task {
            if store.state(of: model) != .downloaded {
                store.download(model.id)
                await store.finished(model.id)
                switch store.state(of: model) {
                case .downloaded: break
                case .failed(let cause): throw DictationFailure(cause)
                default: throw DictationFailure(Copy.callsDownloadCancelled())
                }
            }
            guard model.recognizer == .carrier else { return try await CallListener(model) as any CallEars }
            return try await CarrierCallEars(model, connect: connectAudioCore)
        }
        listener = (model.id, load)
        unloaded = nil
        do { return try await load.value } catch {
            callLog("the recognizer could not be loaded: \((error as? DictationFailure)?.cause ?? "\(error)")")
            if listener?.model == model.id {
                listener = nil
                if store.state(of: model) == .downloaded { unloaded = (model.id, (error as? DictationFailure)?.cause ?? error.localizedDescription) }
            }
            throw error
        }
    }

    /// The voice that Settings says: another model, or another language for Kokoro, takes its place. `model` gets another one ready, as its Download does.
    func mouth(_ language: CallLanguage, of model: CallVoiceModel? = nil) async throws -> CallVoice {
        used()
        loading += 1
        defer { loading -= 1 }
        let choice = Self.choice(model ?? Self.chosen, language)
        if let voice, voice.choice == choice { return try await voice.load.value }
        // the one it takes the place of is only on the disk again; one still downloading goes on
        if let voice { switch states[voice.choice] { case .ready, .activating: states[voice.choice] = nil; default: break } }
        let known = Self.there(choice)
        let speaker = AppPreferences().value(Preference.callVoice)
        states[choice] = known ? .activating(Self.loading(choice)) : .downloading(0)
        let load = Task {
            try await CallVoice(choice, speaker: speaker, speaks: language) { part in
                Task { @MainActor in self.progress(choice, part, known) }
            }
        }
        voice = (choice, load)
        do {
            let loaded = try await load.value
            let took = loadBegan[choice].map { Date().timeIntervalSince($0) } ?? 0
            try Self.write(took, of: choice.model, to: Self.mark(choice))
            // another one was chosen meanwhile
            states[choice] = voice?.choice == choice ? .ready : nil
            return loaded
        } catch {
            callLog("the voice \(choice.model.rawValue) could not be loaded: \(error)")
            states[choice] = voice?.choice == choice ? .failed(error.localizedDescription) : nil
            if voice?.choice == choice { voice = nil }
            throw error
        }
    }

    private func progress(_ choice: CallVoice.Choice, _ part: Double, _ known: Bool) {
        // it comes from another thread, and may come after the end or out of order
        if part >= 1 { loadBegan[choice] = Date() }
        guard known == false, case .downloading(let before) = states[choice] else { return }
        if part >= 1 { return states[choice] = voice?.choice == choice ? .activating(Self.loading(choice)) : nil }
        // by whole hundredths: it is told of every block, and the page would draw again for each
        let whole = (part * 100).rounded(.down) / 100
        if whole > before { states[choice] = .downloading(whole) }
    }

    static var chosen: CallVoiceModel { CallVoiceModel(rawValue: AppPreferences().value(Preference.callVoiceModel)) ?? .kokoro }
    private static func choice(_ model: CallVoiceModel, _ language: CallLanguage) -> CallVoice.Choice { .init(model: model, language: model == .kokoro ? language : nil) }

    private static func loading(_ choice: CallVoice.Choice) -> Loading {
        let last = (try? String(contentsOf: mark(choice), encoding: .utf8)).flatMap(Double.init) ?? 0
        return Loading(began: Date(), takes: last > 0 ? last : choice.model == .qwen ? 8 : 4)
    }

    private static func exists(_ file: URL) -> Bool { FileManager.default.fileExists(atPath: file.path) }

    /// Whether it is on disk: the core says so for its own, which others download and delete too.
    private static func there(_ choice: CallVoice.Choice) -> Bool {
        choice.model == .supertonic ? AudioCatalog.isThere(AudioCatalog.speakingID, hears: false, in: audioModelsRoot()) : exists(mark(choice))
    }

    /// Its folder may not be there yet: Supertonic downloads into the audio core's.
    /// Supertonic's says only how long it took, so one that cannot be written does not lose a voice that loaded; for the others it is what says the model is whole.
    static func write(_ took: Double, of model: CallVoiceModel, to mark: URL) throws {
        do {
            try FileManager.default.createDirectory(at: mark.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(String(format: "%.1f", took).utf8).write(to: mark)
        } catch where model == .supertonic {
            callLog("how long the voice took to load could not be kept: \(error)")
        }
    }

    /// Written when a model has loaded, with the seconds it took, so one half downloaded is not taken for a whole one.
    private static func mark(_ choice: CallVoice.Choice) -> URL { callModelsFolder.appending(path: "ready-\(choice.model.rawValue)\(choice.language?.rawValue ?? "")") }
}
