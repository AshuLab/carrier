import CarrierCore
import Foundation

/// The ears of a call over the audio core, which finds where the person starts and stops talking and writes what they said. What it says between
/// two blocks of the microphone comes with the next one.
actor CarrierCallEars: CallEars {
    private var connection: AudioConnection
    private let connect: ConnectAudioCore
    private let model: String
    private let heard = Heard()
    private var language = CallLanguage.es
    private var stream: (name: String, language: CallLanguage)?
    private var following = false

    init(_ model: SpeechModel, connect: @escaping ConnectAudioCore) async throws {
        self.model = AudioCatalog.coreID(model)
        self.connect = connect
        do {
            connection = try await connect()
            try await connection.prepare(self.model)
        } catch {
            throw DictationFailure.audioCore(error)
        }
    }

    deinit { connection.close() }

    func hear(_ samples: [Float], follows: Bool) async throws -> [CallListener.Event] {
        do {
            // one that went away is opened again, since the ears are kept from call to call
            if await connection.isOpen() == false {
                connection = try await connect()
                try await connection.prepare(model)
                stream = nil
            }
            let stream = try await open()
            if follows != following {
                following = follows
                try await connection.follow(stream, on: follows)
            }
            try await connection.hear(stream, samples)
        } catch {
            throw DictationFailure.audioCore(error)
        }
        do { return try heard.drain() } catch {
            stream = nil
            throw error
        }
    }

    private func open() async throws -> String {
        if let stream, stream.language == language { return stream.name }
        if let stream { try await connection.leave(stream.name) }
        let name = UUID().uuidString, heard = heard
        heard.clear()
        following = false
        try await connection.listen(name, model: model, language: language.rawValue, how: .call) { [language] in heard.take($0, in: language) }
        stream = (name, language)
        return name
    }

    func listen(in language: CallLanguage) { self.language = language }

    func reset() async {
        if let stream {
            do { try await connection.forget(stream.name) } catch { callLog("the turn could not be forgotten: \(DictationFailure.audioCore(error).cause)") }
        }
        heard.clear()
    }

    /// What was said and not yet taken, in order.
    private final class Heard: @unchecked Sendable {
        private let lock = NSLock()
        private var events: [CallListener.Event] = []
        private var failure: DictationFailure?

        func take(_ heard: AudioHeard, in language: CallLanguage) {
            lock.withLock {
                switch heard {
                case .began: events.append(.began)
                case .talking(let words): events.append(.talking(words))
                case .nothing: events.append(.nothing)
                case .said(let words): events.append(isMurmur(words, in: language) ? .nothing : .said(words))
                case .failed(let refusal): failure = DictationFailure(.audioCore(refusal))
                case .partial, .final, .ended: break
                }
            }
        }

        func drain() throws -> [CallListener.Event] {
            try lock.withLock {
                if let failure { throw failure }
                defer { events = [] }
                return events
            }
        }

        func clear() { lock.withLock { events = [] } }
    }
}
