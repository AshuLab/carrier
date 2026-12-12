import CarrierCore
import Foundation

/// The setup the app starts Carrier with: loaded from user defaults, filled by asking the shell when nothing is saved,
/// and again when the person asks, or when a start fails for a tool the saved PATH lacks (`StartController.launch`). Saved on every edit.
final class SetupController: ObservableObject {
    static let shared = SetupController()

    private let store: SetupStore
    /// asks the shell; replaced in tests
    private let detector: () -> Detection?
    /// the engine inside the app, when it has one; replaced in tests
    private let embedded: () -> String?
    /// nothing saved yet: the first launch
    private let isFirstLaunch: Bool
    /// how many times this process started the shell; the self-test shows it stays 0 when values were saved
    private(set) var detectionRuns = 0

    @Published var settings: SetupSettings { didSet { store.save(settings) } }
    /// The advanced "use this carrier" value, as typed; saved on every edit.
    @Published var carrierOverride: String { didSet { store.carrierOverride = carrierOverride } }
    @Published private(set) var detecting = false
    @Published private(set) var message: String?

    private convenience init() { self.init(store: SetupStore(), detector: ShellDetector.run) }

    init(store: SetupStore, detector: @escaping () -> Detection?, embedded: @escaping () -> String? = SetupController.bundledCarrier) {
        self.store = store
        self.detector = detector
        self.embedded = embedded
        let saved = store.load()
        isFirstLaunch = saved == nil
        settings = saved ?? SetupSettings()
        carrierOverride = store.carrierOverride
    }

    /// The entry point of the engine inside this app (`Contents/Resources/engine`), nil in a dev build that was made without it.
    static func bundledCarrier() -> String? {
        embeddedCarrierPath(resources: Bundle.main.resourceURL?.path, fileExists: FileManager.default.fileExists(atPath:))
    }

    /// The engine inside this app, asked of the disk each time.
    var embeddedCarrier: String? { embedded() }

    /// Where `carrier` is, asked of the disk each time: the override, else the engine inside the app, else the Homebrew one when it is executable.
    var carrier: String? { carrierPath(override: carrierOverride, embedded: embeddedCarrier, isExecutable: FileManager.default.isExecutableFile(atPath:)) }

    /// Which of the three the `carrier` found is.
    var source: CarrierSource? { carrierSource(carrier: carrier, override: carrierOverride, embedded: embeddedCarrier) }

    /// Whether the `carrier` found runs: a script has to exist, anything else has to be executable. A typed path can be wrong.
    var carrierRuns: Bool {
        guard let carrier else { return false }
        return carrierNeedsNode(carrier) ? FileManager.default.fileExists(atPath: carrier) : FileManager.default.isExecutableFile(atPath: carrier)
    }

    /// What Start Carrier lacks.
    var missing: [String] { startMissing(settings, carrier: carrier) }

    /// Asks the shell only when nothing was saved. `done` runs once the settings are known: at once, or when the shell answered.
    func detectIfFirstLaunch(then done: @escaping () -> Void) {
        if isFirstLaunch { detect(then: done) } else { done() }
    }

    /// Runs the shell off the main thread and puts what it found in `node` and the `PATH`. A shell that gave no answer leaves
    /// every value as it was.
    func detect(then done: (() -> Void)? = nil) {
        guard detecting == false else { return }
        detecting = true
        message = nil
        detectionRuns += 1
        DispatchQueue.global(qos: .userInitiated).async {
            let detection = self.detector()
            DispatchQueue.main.async {
                if let detection {
                    self.settings.node = detection.node ?? ""
                    self.settings.path = detection.path ?? ""
                } else {
                    self.message = Copy.setupShellNoAnswer(seconds: Int(ShellDetector.limit))
                    self.store.save(self.settings)
                }
                self.detecting = false
                done?()
            }
        }
    }

    /// For the self-test.
    var summary: String {
        "saved \(store.load() != nil), shell runs this launch \(detectionRuns), carrier \(carrier ?? "not found"), not found [\(settings.missing.joined(separator: ", "))]"
    }
}

extension CarrierConfigLauncher {
    /// `carrier config` as the app runs `carrier`: the setup it starts Carrier with, read on the main thread.
    static var app: CarrierConfigLauncher {
        CarrierConfigLauncher(runner: SystemProcessRunner()) {
            let read = { carrierConfigCommand(settings: SetupController.shared.settings, carrier: SetupController.shared.carrier, environment: ProcessInfo.processInfo.environment) }
            return Thread.isMainThread ? read() : DispatchQueue.main.sync(execute: read)
        }
    }
}
