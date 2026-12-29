import Foundation
import Observation

/// The microphone and the speaker of a call on a phone. It takes what it plays out of what it hears.
public protocol PhoneCallAudio: AnyObject, Sendable {
    /// Mono at 16 kHz, until `stop`; it ends by itself when the sound is taken away, as by a phone call.
    func start() async throws -> AsyncStream<[Float]>
    func play(_ samples: [Float], rate: Double)
    func hush()
    func duck(_ on: Bool)
    func stop()
}

/// A call from a phone: the call itself runs on the host (`carrier call-host`), and this carries the sound both ways and shows how it goes.
@MainActor @Observable public final class PhoneCall {
    public struct State: Decodable, Equatable, Sendable {
        public var phase = "preparing"
        public var words = ""
        public var muted = false
        /// Milliseconds since 1970.
        public var answeredAt: Double?
        public var caption: String?
        /// What the agent waits for the person to allow.
        public var asks: String?
        /// The host's settings show the message box as a call opens.
        public var messageBox: Bool?

        public init() {}
    }

    public private(set) var state = State()
    /// Why it ended by itself.
    public private(set) var problem: String?
    @ObservationIgnored private let address: ServiceAddress
    @ObservationIgnored private let audio: any PhoneCallAudio
    @ObservationIgnored private var service: ServiceConnection?
    @ObservationIgnored private var work: Task<Void, Never>?

    public init(_ address: ServiceAddress, audio: any PhoneCallAudio) { (self.address, self.audio) = (address, audio) }

    public func start(locale: Locale = .current) {
        guard work == nil else { return }
        work = Task { await call(locale) }
    }

    public func hangUp() {
        work?.cancel()
        audio.stop()
        // the host hangs up when its phone leaves
        if let service { Task { await service.close() } }
        service = nil
    }

    public func mute(_ on: Bool) { ask("mute", ["on": on]) }
    /// Tells it something with no voice; it answers out loud.
    public func write(_ text: String) { ask("write", ["text": text]) }
    public func answer(allow: Bool) { ask("answer", ["allow": allow]) }

    private struct Nothing: Decodable, Sendable {}
    private func ask(_ command: String, _ fields: [String: some Encodable & Sendable]) {
        guard let service else { return }
        Task {
            do { _ = try await service.request(command, fields, as: Nothing?.self) } catch { fail(error) }
        }
    }

    private func call(_ locale: Locale) async {
        do {
            let service = try await ServiceConnection.open(address)
            guard Task.isCancelled == false else { return await service.close() }
            self.service = service
            let audio = audio
            await service.observe(
                lines: { [weak self] line in
                    guard let notice = try? JSONDecoder().decode(Notice.self, from: line) else { return }
                    switch notice {
                    case .state(let state): Task { @MainActor in self?.show(state) }
                    case .sound(let samples, let rate): audio.play(samples, rate: rate)
                    case .hush: audio.hush()
                    case .duck(let on): audio.duck(on)
                    }
                }, ended: { [weak self] in Task { @MainActor in self?.fail(ControlError.closed) } })
            let heard = try await audio.start()
            try Task.checkCancellation()
            _ = try await service.request("start", ["locale": locale.identifier(.bcp47)], as: Nothing?.self)
            try await send(heard, to: service)
            throw DictationFailure(Copy.callsDeviceChanged())
        } catch { fail(error) }
    }

    /// One piece at a time, each with all that was heard since the last: in order, and a slow network gets fewer and longer ones.
    private func send(_ heard: AsyncStream<[Float]>, to service: ServiceConnection) async throws {
        let (pieces, more) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let waiting = Waiting()
        let taking = Task {
            for await samples in heard {
                waiting.add(samples)
                more.yield()
            }
            more.finish()
        }
        defer { taking.cancel() }
        for await _ in pieces {
            let samples = waiting.take()
            if samples.isEmpty { continue }
            _ = try await service.request("hear", ["sound": AudioSound.encode(samples)], as: Nothing?.self)
        }
        try Task.checkCancellation()
    }

    private func show(_ new: State) {
        guard problem == nil, new.phase != "off" else { return }
        state = new
        if new.phase == "stopped" { end(new.words) }
    }

    private func fail(_ error: Error) {
        guard problem == nil, work?.isCancelled == false else { return }
        end((error as? DictationFailure)?.shown() ?? ConversationModel.words(error))
    }

    private func end(_ reason: String) {
        problem = reason
        hangUp()
    }

    /// What was heard and not sent yet, at most the last seconds: what is older is of no use to a conversation, and the host takes ten at a time.
    private final class Waiting: @unchecked Sendable {
        private let lock = NSLock()
        private var samples: [Float] = []
        func add(_ new: [Float]) { lock.withLock { samples = Array((samples + new).suffix(8 * 16_000)) } }
        func take() -> [Float] {
            lock.withLock {
                defer { samples = [] }
                return samples
            }
        }
    }

    enum Notice: Decodable {
        case state(State), sound([Float], rate: Double), hush, duck(Bool)

        private enum Key: CodingKey { case event, sound, rate, on }

        init(from decoder: any Decoder) throws {
            let fields = try decoder.container(keyedBy: Key.self)
            switch try fields.decode(String.self, forKey: .event) {
            case "state": self = .state(try State(from: decoder))
            case "sound": self = .sound(AudioSound.decode(try fields.decode(String.self, forKey: .sound)), rate: try fields.decode(Double.self, forKey: .rate))
            case "hush": self = .hush
            case "duck": self = .duck(try fields.decode(Bool.self, forKey: .on))
            case let other: throw DecodingError.dataCorruptedError(forKey: .event, in: fields, debugDescription: other)
            }
        }
    }
}
