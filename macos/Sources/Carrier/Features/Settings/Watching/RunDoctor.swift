import CarrierCore
import Foundation

/// Asks This Mac's server's doctor for its checks, as Watching does when it opens and on Check again, and as Identities does when it opens: not awaited, the store ignores a run
/// while one is running and runs only with an `engine.json`, and what it answers is `AppHealth.doctor.state`.
@MainActor func runSettingsDoctor() {
    let configExists = StartController.shared.configExists
    Task { await AppHealth.doctor.check(configExists: configExists) }
}
