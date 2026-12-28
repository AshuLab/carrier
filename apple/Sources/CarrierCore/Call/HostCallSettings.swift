import Foundation
import Observation

/// What is chosen for the calls of phones with a host, and what there is to choose. The host keeps it (`carrier call-host`): every device that calls it has the same.
public struct CallSettings: Decodable, Equatable, Sendable {
    public struct Model: Decodable, Equatable, Sendable, Identifiable {
        public let id, label: String
    }
    public struct Voice: Decodable, Equatable, Sendable, Identifiable {
        public let id, name: String
        public let female: Bool
        /// What it is like, as the host names it (`callVoiceTrait`).
        public let trait: String?
    }

    public var agents: [String]
    public var agent: String?
    /// The ones of `agent`.
    public var models: [Model]
    /// Empty is automatic, as in `language`.
    public var model: String
    public var languages: [String]
    public var language: String
    /// What a call speaks now.
    public var spoken: String
    public var voices: [Voice]
    public var voice: String?
    /// The host has the voice model: hearing a voice downloads nothing.
    public var canSample: Bool
    /// The message box shows as a call opens.
    public var messageBox: Bool
}

/// What a voice is like, from the name the audio core gives it; `other` for one this app does not know.
public func callVoiceTrait(_ name: String?) -> Copy.CallsVoiceTrait {
    switch name {
    case "mellow": .mellow
    case "playful": .playful
    case "announcer": .announcer
    case "confident": .confident
    case "gentle": .gentle
    case "dynamic": .dynamic
    case "deep": .deep
    case "polished": .polished
    case "youthful": .youthful
    default: .other
    }
}

/// The calls page of a host: reads the settings, changes one and asks for a phrase in a voice.
@MainActor @Observable public final class HostCallSettings {
    public struct Change: Encodable, Sendable {
        public var agent, model, language, voice: String?
        public var messageBox: Bool?
        fileprivate var locale = ""

        public init(agent: String? = nil, model: String? = nil, language: String? = nil, voice: String? = nil, messageBox: Bool? = nil) {
            (self.agent, self.model, self.language, self.voice, self.messageBox) = (agent, model, language, voice, messageBox)
        }
    }

    public private(set) var settings: CallSettings?
    public private(set) var problem: String?
    @ObservationIgnored private let ask: Ask
    @ObservationIgnored private let locale: String
    /// The last request: the answer of one before it says what is no longer so.
    @ObservationIgnored private var round = 0
    /// The host is asked one change after another, in the order they were made.
    @ObservationIgnored private var last: Task<Void, Never>?

    /// Asks the host's call service on a connection that lasts as long as the answer.
    struct Ask: Sendable {
        let address: ServiceAddress
        func callAsFunction<Params: Encodable & Sendable, Reply: Decodable & Sendable>(_ command: String, _ params: Params, as _: Reply.Type = Reply.self) async throws -> Reply {
            let service = try await ServiceConnection.open(address)
            do {
                let reply = try await service.request(command, params, as: Reply.self, timeout: .seconds(60))  // a voice can have to load first
                await service.close()
                return reply
            } catch {
                await service.close()
                throw error
            }
        }
    }

    public init(_ address: ServiceAddress, locale: Locale = .current) { (ask, self.locale) = (Ask(address: address), locale.identifier(.bcp47)) }

    public func load() async {
        round += 1
        let mine = round
        do {
            let new: CallSettings = try await ask("settings", ["locale": locale])
            if mine == round { (settings, problem) = (new, nil) }
        } catch is CancellationError {
        } catch { if mine == round { problem = ConversationModel.words(error) } }
    }

    /// What is chosen shows at once; what the host refuses goes back to what it has.
    public func change(_ change: Change) {
        if let agent = change.agent {
            settings?.agent = agent
            settings?.model = ""
            settings?.models = []
        }
        if let model = change.model { settings?.model = model }
        if let language = change.language { settings?.language = language }
        if let voice = change.voice { settings?.voice = voice }
        if let messageBox = change.messageBox { settings?.messageBox = messageBox }
        var change = change
        change.locale = locale
        round += 1
        let (mine, before) = (round, last)
        last = Task { [ask, change] in
            await before?.value
            do {
                let new: CallSettings = try await ask("change", change)
                if mine == round { (settings, problem) = (new, nil) }
            } catch {
                guard mine == round else { return }
                let words = ConversationModel.words(error)
                await load()
                problem = words
            }
        }
    }

    /// A WAV of a phrase in `voice`; `problem` says why there is none.
    public func sample(_ voice: String) async -> Data? {
        struct Sample: Decodable, Sendable { let sound: String; let rate: Double }
        problem = nil
        do {
            let sample: Sample = try await ask("sample", ["locale": locale, "voice": voice])
            return wavData(AudioClip(samples: AudioSound.decode(sample.sound), sampleRate: sample.rate))
        } catch {
            if Task.isCancelled == false { problem = ConversationModel.words(error) }
            return nil
        }
    }
}
