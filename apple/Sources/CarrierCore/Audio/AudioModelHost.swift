import Foundation

/// The speech models the core holds, for `ModelStore`: read from the core's folder, downloaded and deleted by the core.
public struct AudioModelHost: HostedModels {
    public let root: URL
    private let connect: ConnectAudioCore

    public init(root: URL, connect: @escaping ConnectAudioCore) {
        self.root = root
        self.connect = connect
    }

    public func folder(for model: SpeechModel) -> URL { root.appending(path: AudioCatalog.coreID(model)) }

    public func isThere(_ model: SpeechModel) -> Bool { AudioCatalog.isThere(AudioCatalog.coreID(model), hears: true, in: root) }

    public func download(_ model: SpeechModel, progress: @MainActor @Sendable (Double) -> Void) async throws {
        let connection = try await connect()
        defer { connection.close() }
        do {
            try await connection.download(AudioCatalog.coreID(model), progress: progress)
        } catch ControlError.remote(let refusal) {
            throw Self.failure(refusal)
        }
    }

    public func delete(_ model: SpeechModel) async throws {
        let connection = try await connect()
        defer { connection.close() }
        try await connection.delete(AudioCatalog.coreID(model))
    }

    static func failure(_ refusal: Refusal) -> ModelDownloadFailure {
        switch refusal.code {
        case "audio.noConnection": .noConnection
        case "audio.noSpace": .noSpace
        case "audio.didNotCheck": .didNotCheck
        default: .other(refusal.params["detail"]?.text ?? refusal.shown())
        }
    }
}
