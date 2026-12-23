import CarrierCore
import CarrierUI
import SwiftUI

/// The Mac's General page as far as the phone has it (how times are written), whether deleting a session asks first, and what the app keeps on the phone.
struct GeneralSettings: View {
    let keeper: SessionCacheKeeper?
    @State private var cached = 0
    @State private var asksClear = false
    @AppStorage(Preference.displayTimeStyle) private var timeStyle
    @AppStorage(Preference.displayClock) private var clockHours
    @AppStorage(Preference.chatConfirmDelete) private var confirmDelete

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
        SettingsGroup(id: "storage", title: Copy.phoneStorageTitle(), footer: Copy.phoneStorageFooter(limit: bytes(SessionCacheKeeper.phoneLimit))) {
            SettingsTabRow(id: "offline-cache", title: Copy.phoneStorageCache(), detail: "") {
                Text(bytes(cached)).foregroundStyle(.secondary)
            }
            .task { cached = await keeper?.size() ?? 0 }
            Button(Copy.phoneStorageClear(), role: .destructive) { asksClear = true }
                .disabled(cached == 0)
                .confirmationDialog(Copy.phoneStorageClearTitle(), isPresented: $asksClear, titleVisibility: .visible) {
                    Button(Copy.phoneStorageClear(), role: .destructive) {
                        Task {
                            await keeper?.clear()
                            cached = await keeper?.size() ?? 0
                        }
                    }
                    Button(Copy.alertCancel(), role: .cancel) {}
                } message: {
                    Text(Copy.phoneStorageClearMessage())
                }
        }
    }

    private func bytes(_ count: Int) -> String { ByteCountFormatter.string(fromByteCount: Int64(count), countStyle: .file) }
}
