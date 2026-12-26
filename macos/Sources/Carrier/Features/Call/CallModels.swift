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
    @ObservationIgnored private var listener: Task<CallListener, Error>?
    @ObservationIgnored private var voice: (choice: CallVoice.Choice, load: Task<CallVoice, Error>)?
    /// Only of the ones being got ready, ready or failed; the rest is read from the disk.
    @ObservationIgnored private var loadBegan: [CallVoice.Choice: Date] = [:]
    private var states: [CallVoice.Choice: State] = [:]

    func state(_ model: CallVoiceModel, _ language: String) -> State {
        _ = deleted
        let choice = Self.choice(model, language)
        return states[choice] ?? (Self.exists(Self.mark(choice)) ? .onDisk : .absent)
    }

    /// How much of the ears is downloaded, while they are.
    private(set) var earsPart: Double?
    @ObservationIgnored private var earsFailure: String?
    private var loading = 0
    /// Moves when a model is deleted: the rest is read from the disk, which nothing observes.
    private var deleted = 0

    var earsState: State {
        _ = (deleted, loading)
        if let earsPart { return .downloading(earsPart) }
        return Self.exists(Self.earsMark) ? .onDisk : earsFailure.map { .failed($0) } ?? .absent
    }

    /// Nothing is deleted under a call, or while a model is being downloaded or loaded.
    var busy: Bool { loading > 0 || CallController.shared.active }
    func canDelete(_ part: CallModelPart) -> Bool {
        _ = deleted
        return part.exists()
    }

    /// Frees what a model takes; the call that needs it again downloads it.
    func delete(_ part: CallModelPart) throws {
        guard busy == false else { return }
        CallSample.shared.stop()
        release()
        states = [:]
        earsFailure = nil
        defer { deleted += 1 }
        try part.delete()
    }

    @ObservationIgnored private var idle: Task<Void, Never>?

    /// How much of what a call still lacks is downloaded, by the one that has the most left; nil when nothing is being downloaded.
    func downloading(_ language: String) -> Double? {
        let voice: Double? = if case .downloading(let part) = state(Self.chosen, language) { part } else { nil }
        return [voice, earsPart].compactMap(\.self).min()
    }

    /// Whether a call can start with nothing to download.
    func onDisk(_ language: String) -> Bool { Self.exists(Self.earsMark) && Self.exists(Self.mark(Self.choice(Self.chosen, language))) }

    /// About how much a call would download now.
    func missingMegabytes(_ language: String) -> Int {
        (Self.exists(Self.earsMark) ? 0 : 600) + (Self.exists(Self.mark(Self.choice(Self.chosen, language))) ? 0 : Self.chosen == .kokoro ? 90 : 1000)
    }

    /// Loads what a call needs before it is asked for, never downloading it.
    func warm(_ language: String) async {
        guard onDisk(language) else { return }
        async let ears = try? ears()
        async let mouth = try? mouth(language)
        _ = await (ears, mouth)
    }

    /// Downloads and loads the chosen voice, and the ears when they are not on this Mac yet, so the first call does not wait for them.
    func fetch(_ language: String) async {
        async let ears = Self.exists(Self.earsMark) ? nil : try? ears()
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

    func ears() async throws -> CallListener {
        used()
        loading += 1
        defer { loading -= 1 }
        if let listener { return try await listener.value }
        if Self.exists(Self.earsMark) == false { (earsPart, earsFailure) = (0, nil) }
        let load = Task {
            try await CallListener { part in
                Task { @MainActor in if let before = self.earsPart, part > before { self.earsPart = (part * 100).rounded(.down) / 100 } }
            }
        }
        listener = load
        defer { earsPart = nil }
        do {
            let loaded = try await load.value
            try Data().write(to: Self.earsMark)
            return loaded
        } catch {
            callLog("the recognizer could not be loaded: \(error)")
            (listener, earsFailure) = (nil, error.localizedDescription)
            throw error
        }
    }

    /// The voice that Settings says: another model, or another language for Kokoro, takes its place.
    func mouth(_ language: String) async throws -> CallVoice {
        used()
        loading += 1
        defer { loading -= 1 }
        let choice = Self.choice(Self.chosen, language)
        if let voice, voice.choice == choice { return try await voice.load.value }
        // the one it takes the place of is only on the disk again; one still downloading goes on
        if let voice { switch states[voice.choice] { case .ready, .activating: states[voice.choice] = nil; default: break } }
        let known = Self.exists(Self.mark(choice))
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
            try Data(String(format: "%.1f", took).utf8).write(to: Self.mark(choice))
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
    private static func choice(_ model: CallVoiceModel, _ language: String) -> CallVoice.Choice { .init(model: model, language: model == .qwen ? "" : language) }

    private static func loading(_ choice: CallVoice.Choice) -> Loading {
        let last = (try? String(contentsOf: mark(choice), encoding: .utf8)).flatMap(Double.init) ?? 0
        return Loading(began: Date(), takes: last > 0 ? last : choice.model == .qwen ? 8 : 4)
    }

    private static let earsMark = callModelsFolder.appending(path: "ready-ears")
    private static func exists(_ file: URL) -> Bool { FileManager.default.fileExists(atPath: file.path) }

    /// Written when a model has loaded, with the seconds it took, so one half downloaded is not taken for a whole one.
    private static func mark(_ choice: CallVoice.Choice) -> URL { callModelsFolder.appending(path: "ready-\(choice.model.rawValue)\(choice.language)") }
}
