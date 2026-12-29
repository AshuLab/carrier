import Foundation

// What the app asks of the audio core and what the core says (src/audio/{requests,replies,pcm}.ts).

public enum AudioHow: String, Sendable { case dictation, call }

public enum AudioRequest: Sendable, Equatable {
    case models
    case download(model: String), cancelDownload(model: String), deleteModel(model: String), prepare(model: String)
    /// A nil language lets a model that can detect it do so.
    case listen(stream: String, model: String, language: String?, how: AudioHow)
    case hear(stream: String, sound: String)
    case follow(stream: String, on: Bool)
    case forget(stream: String), finish(stream: String), leave(stream: String)
    case speak(utterance: String, model: String, voice: String, language: String, text: String)
    case hush(utterance: String)

    enum Field: Encodable, Equatable {
        case text(String), flag(Bool), null

        func encode(to encoder: Encoder) throws {
            var single = encoder.singleValueContainer()
            switch self {
            case .text(let text): try single.encode(text)
            case .flag(let flag): try single.encode(flag)
            case .null: try single.encodeNil()
            }
        }
    }

    var wire: (cmd: String, fields: [String: Field]) {
        switch self {
        case .models: ("models", [:])
        case .download(let model): ("download", ["model": .text(model)])
        case .cancelDownload(let model): ("cancelDownload", ["model": .text(model)])
        case .deleteModel(let model): ("deleteModel", ["model": .text(model)])
        case .prepare(let model): ("prepare", ["model": .text(model)])
        case .listen(let stream, let model, let language, let how):
            ("listen", ["stream": .text(stream), "model": .text(model), "language": language.map { .text($0) } ?? .null, "how": .text(how.rawValue)])
        case .hear(let stream, let sound): ("hear", ["stream": .text(stream), "sound": .text(sound)])
        case .follow(let stream, let on): ("follow", ["stream": .text(stream), "on": .flag(on)])
        case .forget(let stream): ("forget", ["stream": .text(stream)])
        case .finish(let stream): ("finish", ["stream": .text(stream)])
        case .leave(let stream): ("leave", ["stream": .text(stream)])
        case .speak(let utterance, let model, let voice, let language, let text):
            ("speak", ["utterance": .text(utterance), "model": .text(model), "voice": .text(voice), "language": .text(language), "text": .text(text)])
        case .hush(let utterance): ("hush", ["utterance": .text(utterance)])
        }
    }
}

public struct AudioModelStatus: Decodable, Equatable, Sendable {
    public struct Voice: Decodable, Equatable, Sendable {
        public let id: String
        public let name: String
        public let female: Bool
        public let trait: String
    }

    public enum State: Decodable, Equatable, Sendable {
        case absent, ready
        /// `0...1`.
        case downloading(Double)
        case failed(Refusal)

        private enum Keys: String, CodingKey { case state = "is", part, error, code, params }

        public init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: Keys.self)
            switch try values.decode(String.self, forKey: .state) {
            case "absent": self = .absent
            case "ready": self = .ready
            case "downloading": self = .downloading(try values.decode(Double.self, forKey: .part))
            case "failed":
                self = .failed(Refusal(code: try values.decode(String.self, forKey: .code), params: try values.decode([String: TextParam].self, forKey: .params), text: try values.decode(String.self, forKey: .error)))
            default: throw DecodingError.dataCorruptedError(forKey: .state, in: values, debugDescription: "unknown state")
            }
        }
    }

    public let id: String
    public let does: String
    public let name: String
    public let maker: String
    public let licence: String
    public let card: URL
    public let languages: [String]
    public let bytes: Int64
    public let state: State
    public let inUse: Bool
    /// Of one that hears.
    public let detectsLanguage: Bool?
    public let partial: String?
    public let inCalls: Bool?
    /// Of one that speaks.
    public let voices: [Voice]?
}

public enum AudioHeard: Decodable, Equatable, Sendable {
    case partial(firm: String, tentative: String)
    case final(String)
    case ended, began, nothing
    case talking(String), said(String)
    case failed(Refusal)

    private enum Keys: String, CodingKey { case kind = "is", firm, tentative, text, error, code, params }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Keys.self)
        func text(_ key: Keys) throws -> String { try values.decode(String.self, forKey: key) }
        switch try text(.kind) {
        case "partial": self = .partial(firm: try text(.firm), tentative: try text(.tentative))
        case "final": self = .final(try text(.text))
        case "ended": self = .ended
        case "began": self = .began
        case "talking": self = .talking(try text(.text))
        case "nothing": self = .nothing
        case "said": self = .said(try text(.text))
        case "failed": self = .failed(Refusal(code: try text(.code), params: try values.decode([String: TextParam].self, forKey: .params), text: try text(.error)))
        default: throw DecodingError.dataCorruptedError(forKey: .kind, in: values, debugDescription: "unknown")
        }
    }
}

enum AudioNotice: Decodable {
    case models([AudioModelStatus])
    case heard(stream: String, AudioHeard)
    case sound(utterance: String, sound: String, rate: Double)

    private enum Keys: String, CodingKey { case event, models, stream, heard, utterance, sound, rate }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Keys.self)
        switch try values.decode(String.self, forKey: .event) {
        case "models": self = .models(try values.decode([AudioModelStatus].self, forKey: .models))
        case "heard": self = .heard(stream: try values.decode(String.self, forKey: .stream), try values.decode(AudioHeard.self, forKey: .heard))
        case "sound":
            self = .sound(utterance: try values.decode(String.self, forKey: .utterance), sound: try values.decode(String.self, forKey: .sound), rate: try values.decode(Double.self, forKey: .rate))
        default: throw DecodingError.dataCorruptedError(forKey: .event, in: values, debugDescription: "unknown")
        }
    }
}

/// Sound as it travels: 16-bit little-endian mono samples in base64.
public enum AudioSound {
    public static func encode(_ samples: [Float]) -> String {
        let whole = samples.map { Int16((max(-1, min(1, $0)) * 32_767).rounded()).littleEndian }
        return whole.withUnsafeBytes { Data($0) }.base64EncodedString()
    }

    public static func decode(_ text: String) -> [Float] {
        let bytes = [UInt8](Data(base64Encoded: text) ?? Data())
        return stride(from: 0, to: bytes.count - 1, by: 2).map { Float(Int16(bitPattern: UInt16(bytes[$0]) | UInt16(bytes[$0 + 1]) << 8)) / 32_768 }
    }
}
