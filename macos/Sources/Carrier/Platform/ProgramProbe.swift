import CarrierCore
import Foundation

/// What the onboarding model asks of this Mac and its server: `git` and `gh` are run here, the agents are This Mac's server's to say (the Providers page's request), starting
/// that server in the background when it does not run.
struct SystemOnboardingToolProbes: OnboardingToolProbes {
    /// Starts the service the way the app does at open: only while "Start this Mac's server when the app opens" is on, and never with an alert, whether `node` or `carrier` is missing or the start fails
    /// (the model says the server is unavailable, Settings says what is missing, and a failed start is in the log).
    @MainActor func startServer() async -> Bool {
        await withCheckedContinuation { continuation in SessionsHostStarter.shared.checkWithoutAlerts { continuation.resume(returning: $0) } }
    }

    func providers() async throws -> HostProviders {
        try await HostConnections.shared.thisMac.client.providers()
    }

    func node() async -> OnboardingProgramAnswer { await ProgramProbe.node(environment: await ProgramProbe.environment(), detected: await ProgramProbe.detectedNode()) }
    func git() async -> OnboardingProgramAnswer { await ProgramProbe.git(environment: await ProgramProbe.environment()) }
    func gh() async -> OnboardingProgramAnswer { await ProgramProbe.gh(environment: await ProgramProbe.environment()) }
}

/// The runs of `node`, `git` and `gh`, off the main thread, with the `PATH` the engine and the sessions service use, so they find what an agent would.
enum ProgramProbe {
    @MainActor static func environment() -> [String: String] {
        let setup = SetupController.shared.settings
        return ProcessInfo.processInfo.environment.merging(["PATH": enginePath(detected: setup.path, node: setup.node), "GH_PROMPT_DISABLED": "1", "GH_NO_UPDATE_NOTIFIER": "1"]) { _, new in new }
    }

    /// The node the app found (`zsh -ilc`, saved in the setup): what the engine runs under.
    @MainActor static func detectedNode() -> String { SetupController.shared.settings.node }

    /// `node --version`, of the node the app found, else the first on the `PATH` (a detection that has not ended yet). Too old is a state of its own: the engine would crash on it.
    static func node(environment: [String: String], detected: String) async -> OnboardingProgramAnswer {
        await Task.detached {
            let isExecutable = FileManager.default.isExecutableFile(atPath:)
            let found = detected.hasPrefix("/") && isExecutable(detected) ? detected : findExecutable("node", path: environment["PATH"] ?? "", isExecutable: isExecutable)
            guard let path = found else { return .missing }
            let version = run(path, ["--version"], environment, what: "node --version")
            return onboardingNodeAnswer(path: path, output: version?.status == 0 ? version?.text : nil)
        }.value
    }

    static func git(environment: [String: String]) async -> OnboardingProgramAnswer {
        await Task.detached {
            guard let path = findExecutable("git", path: environment["PATH"] ?? "", isExecutable: FileManager.default.isExecutableFile(atPath:)) else { return .missing }
            // `/usr/bin/git` is a shim that, without the developer tools, asks macOS to install them: it is not run until `xcode-select` says they are there
            if path == "/usr/bin/git" {
                guard let tools = run("/usr/bin/xcode-select", ["-p"], environment, what: "xcode-select -p"), tools.status == 0 else { return .missing }
            }
            guard let version = run(path, ["--version"], environment, what: "git --version"), version.status == 0 else { return .missing }
            return .found(OnboardingToolDetail(path: path, version: parseGitVersion(version.text)))
        }.value
    }

    static func gh(environment: [String: String]) async -> OnboardingProgramAnswer {
        await Task.detached {
            guard let path = findExecutable("gh", path: environment["PATH"] ?? "", isExecutable: FileManager.default.isExecutableFile(atPath:)) else { return .missing }
            // `gh auth status` asks GitHub, so it gets longer than a `--version`
            guard let auth = run(path, ["auth", "status"], environment, what: "gh auth status", limit: 10) else { return .found(OnboardingToolDetail(path: path)) }
            switch ghSignedIn(status: auth.status, timedOut: auth.timedOut, output: auth.text) {
            case true?: return .found(OnboardingToolDetail(path: path, signedIn: true))
            case false?: return .notSignedIn
            case nil: return .found(OnboardingToolDetail(path: path))
            }
        }.value
    }

    /// A program that cannot start is logged and read as no answer.
    private static func run(_ program: String, _ arguments: [String], _ environment: [String: String], what: String, limit: TimeInterval = 5) -> (text: String, status: Int32, timedOut: Bool)? {
        do { return try shortRun(program, arguments, environment: environment, limit: limit) } catch {
            FileHandle.standardError.write(Data("carrier: onboarding could not run \(what): \(error)\n".utf8))
            return nil
        }
    }
}
