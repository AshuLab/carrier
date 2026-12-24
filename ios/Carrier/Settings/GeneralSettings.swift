import CarrierCore
import CarrierUI
import SwiftUI

/// The Mac's General page as far as the phone has it (how times are written), whether deleting a session asks first, and what the app keeps on the phone.
struct GeneralSettings: View {
    @State private var cached = 0
    @State private var asksClear = false
    @AppStorage(Preference.displayTimeStyle) private var timeStyle
    @AppStorage(Preference.displayClock) private var clockHours
    @AppStorage(Preference.chatConfirmDelete) private var confirmDelete
    @AppStorage(Preference.storageCacheLimit) private var storedLimit

    var body: some View {
        let page = generalPage()
        SettingsGroup(id: "display", title: page.display) {
            ChoiceRow(choice: .timeFormat, id: "time-format", title: page.timeFormat.title, value: timeStyle == .relative ? page.relative : page.clockOption)
            ChoiceRow(
                choice: .clock, id: "clock", title: page.clock.title,
                value: [ClockHours.system: page.system, .h12: page.hours12, .h24: page.hours24][clockHours] ?? page.system)
        }
        SettingsGroup(id: "sessions", title: Copy.chatSettingsSessions(), footer: Copy.chatSettingsAskBeforeDeletingDetail()) {
            SettingsTabRow(id: "ask-before-deleting-a-session", title: Copy.chatSettingsAskBeforeDeleting(), detail: "") {
                Toggle(Copy.chatSettingsAskBeforeDeleting(), isOn: $confirmDelete).labelsHidden()
            }
        }
        SettingsGroup(id: "storage", title: Copy.storageTitle(), footer: Copy.storageFooter()) {
            SettingsTabRow(id: "offline-cache", title: Copy.storageCache(), detail: "") {
                Text(CacheLimit.words(bytes: cached)).foregroundStyle(.secondary)
            }
            // again when a new limit was picked: what is over it goes
            .task(id: storedLimit) {
                await SessionCacheKeeper.app?.trim()
                cached = await SessionCacheKeeper.app?.size() ?? 0
            }
            ChoiceRow(choice: .cacheLimit, id: "cache-limit", title: Copy.storageLimit(), value: CacheLimit.words(bytes: CacheLimit.chosen(storedLimit) * 1_000_000))
            Button(Copy.storageClear(), role: .destructive) { asksClear = true }
                .disabled(cached == 0)
                .confirmationDialog(Copy.storageClearTitle(), isPresented: $asksClear, titleVisibility: .visible) {
                    Button(Copy.storageClear(), role: .destructive) {
                        Task {
                            await SessionCacheKeeper.app?.clear()
                            cached = await SessionCacheKeeper.app?.size() ?? 0
                        }
                    }
                    Button(Copy.alertCancel(), role: .cancel) {}
                } message: {
                    Text(Copy.storageClearMessage())
                }
        }
    }
}
