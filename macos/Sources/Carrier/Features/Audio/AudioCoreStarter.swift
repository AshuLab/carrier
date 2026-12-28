import CarrierCore
import Foundation

/// Where the audio core keeps its models.
func audioModelsRoot() -> URL { URL(fileURLWithPath: CarrierPlaces().audioModels) }

/// A connection to This Mac's audio core, which is started when it does not answer. Never under `--fixture`.
@Sendable func connectAudioCore() async throws -> AudioConnection {
    let socket = CarrierPlaces().audioSocket
    if let connection = try? await AudioConnection.open(path: socket) { return connection }
    try await AudioCoreStarter.shared.start()
    return try await AudioConnection.open(path: socket)
}

@MainActor private final class AudioCoreStarter {
    static let shared = AudioCoreStarter()
    private var starting: Task<Void, Error>?

    /// Asked while a start runs, it waits for that one.
    func start() async throws {
        if let starting { return try await starting.value }
        let start = Task {
            guard CommandLine.arguments.contains("--fixture") == false else { throw DictationFailure.audioCore(ControlError.closed) }
            let settings = SetupController.shared.settings, carrier = SetupController.shared.carrier
            guard let command = startAudioHostCommand(settings: settings, carrier: carrier, environment: ProcessInfo.processInfo.environment) else {
                throw DictationFailure(sessionsHostNotice(missing: startMissing(settings, carrier: carrier))?.line ?? "")
            }
            if let failure = await StartController.launcher.launch(command, name: Copy.lifecycleAudioCoreName()) {
                FileHandle.standardError.write(Data("carrier: the audio core did not start: \(failure.reason)\n".utf8))
                throw DictationFailure(failure.reason)
            }
        }
        starting = start
        defer { starting = nil }
        try await start.value
    }
}
