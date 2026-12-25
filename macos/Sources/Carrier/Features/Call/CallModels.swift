import CarrierCore
import Foundation
import Observation

/// The models of a call: each loaded once, and how far each voice is from being ready.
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
        let choice = Self.choice(model, language)
        return states[choice] ?? (FileManager.default.fileExists(atPath: Self.mark(choice).path) ? .onDisk : .absent)
    }

    func ears() async throws -> CallListener {
        let load = listener ?? Task { try await CallListener() }
        listener = load
        do { return try await load.value } catch {
            listener = nil
            throw error
        }
    }

    /// The voice that Settings says: another model, or another language for Kokoro, takes its place.
    func mouth(_ language: String) async throws -> CallVoice {
        let choice = Self.choice(Self.chosen, language)
        if let voice, voice.choice == choice { return try await voice.load.value }
        // the one it takes the place of is only on the disk again; one still downloading goes on
        if let voice { switch states[voice.choice] { case .ready, .activating: states[voice.choice] = nil; default: break } }
        let known = FileManager.default.fileExists(atPath: Self.mark(choice).path)
        states[choice] = known ? .activating(Self.loading(choice)) : .downloading(0)
        let load = Task {
            try await CallVoice(choice) { part in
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

    static var chosen: CallVoiceModel { CallVoiceModel(rawValue: AppPreferences().value(Preference.callVoiceModel)) ?? .qwen }
    private static func choice(_ model: CallVoiceModel, _ language: String) -> CallVoice.Choice { .init(model: model, language: model == .qwen ? "" : language) }

    private static func loading(_ choice: CallVoice.Choice) -> Loading {
        let last = (try? String(contentsOf: mark(choice), encoding: .utf8)).flatMap(Double.init) ?? 0
        return Loading(began: Date(), takes: last > 0 ? last : choice.model == .qwen ? 8 : 4)
    }

    /// Written when a model has loaded, with the seconds it took, so one half downloaded is not taken for a whole one.
    private static func mark(_ choice: CallVoice.Choice) -> URL { callModelsFolder.appending(path: "ready-\(choice.model.rawValue)\(choice.language)") }
}
