import CarrierCore
import Foundation
import os

/// Keeps what the share sheet may reach (`ShareAccess`) in step with the servers and the lock.
@MainActor final class ShareKeeper {
    private let registry: ServerRegistry
    private var kept: ShareAccess?
    private var watching: RegistryObservation?
    private let log = Logger(subsystem: "dev.ashulab.carrier.ios", category: "share")

    init(registry: ServerRegistry) {
        self.registry = registry
        watching = registry.observe { [weak self] in Task { @MainActor in self?.keep() } }
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.keep() } }
        keep()
    }

    private func keep() {
        let access = registry.shareAccess(asksPerson: AppPreferences().lockRequired)
        guard access != kept else { return }
        do {
            try ShareAccessStore().write(access)
            kept = access
        } catch {
            log.error("the share sheet was not told of the servers: \(String(describing: error))")
        }
    }
}
