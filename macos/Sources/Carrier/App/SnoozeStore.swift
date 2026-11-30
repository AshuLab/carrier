import CarrierCore
import Observation
import SwiftUI

/// The sessions put off for later, with when each comes back, kept in user defaults (`SidebarStore.snoozed`) so they survive a relaunch. They
/// are on this Mac only, as the pins are: the host does not know of them. `PanelModel` reads `entries` into the rows (`snoozedUntil`) and
/// wakes the ones whose time came.
@MainActor @Observable final class SnoozeStore {
    private(set) var entries: [String: Date]
    @ObservationIgnored private let store: SidebarStore
    /// Said when a snooze is made or undone, for the lists to be drawn again.
    @ObservationIgnored var changed: () -> Void = {}

    init(store: SidebarStore = SidebarStore()) {
        self.store = store
        entries = store.snoozed
    }

    /// A time that is not in the future cannot hold (`activeSnoozes` would drop it at once and the row would never leave), so it is refused.
    func snooze(_ id: String, until date: Date) {
        guard date > Date() else { return }
        entries[id] = date
        store.snoozed = entries
        changed()
    }

    /// Brings a session back now.
    func wake(_ id: String) {
        guard entries[id] != nil else { return }
        entries[id] = nil
        store.snoozed = entries
        changed()
    }

    /// Keeps what still holds (`activeSnoozes`); the lists have been drawn from it already, so nothing is told.
    func settle(_ active: [String: Date]) {
        guard active != entries else { return }
        entries = active
        store.snoozed = active
    }
}
