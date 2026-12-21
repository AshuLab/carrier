import CarrierCore
import CarrierUI
import SwiftUI

/// The Mac's General page as far as the phone has it (how times are written), and whether deleting a session asks first.
struct GeneralSettings: View {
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
    }
}
