import AppKit
import CarrierCore
import SwiftUI

/// What the Engine page shows and changes of `orchestratorProfile` (CarrierCore/EngineIdentity.swift): what This Mac's server runs on (`getEngineConfig`), asked each time the page
/// appears, the file changes or the app comes back to the front, sent to the engine as the person chooses (`setOrchestratorProfile`, which writes the file and runs on it), then read back.
@MainActor final class EngineIdentityStore: ObservableObject {
    @Published private(set) var failure: String?

    var identity: EngineIdentity? { EngineConfigStore.shared.file(host: HostConnections.shared.thisMac.id).map(EngineIdentity.init(config:)) }

    func load() { Task { await ThisMacStores.readEngineConfig() } }

    /// nil is the default, which takes the key out of the file. What the engine answers to running on it is `ReloadNote`'s.
    func choose(_ name: String?) {
        Task {
            failure = await saveToEngine(.orchestratorProfile(name)).problem
            // the failure is the row's problem, which is not read aloud by itself
            if let failure { AccessibilityNotification.Announcement(failure).post() }
        }
    }
}
