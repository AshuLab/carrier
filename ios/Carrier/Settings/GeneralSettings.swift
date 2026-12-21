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
            SettingsTabRow(id: "time-format", title: page.timeFormat.title, detail: page.timeFormat.detail) {
                ChoicePopUp(label: page.timeFormat.title, options: [(value: TimeStyle.relative, title: page.relative), (value: .clock, title: page.clockOption)], selection: $timeStyle)
            }
            SettingsTabRow(id: "clock", title: page.clock.title, detail: page.clock.detail) {
                ChoicePopUp(label: page.clock.title, options: [(value: ClockHours.system, title: page.system), (value: .h12, title: page.hours12), (value: .h24, title: page.hours24)], selection: $clockHours)
            }
        }
        SettingsGroup(id: "sessions", title: Copy.chatSettingsSessions()) {
            SettingsTabRow(id: "ask-before-deleting-a-session", title: Copy.chatSettingsAskBeforeDeleting(), detail: Copy.chatSettingsAskBeforeDeletingDetail()) {
                Toggle(Copy.chatSettingsAskBeforeDeleting(), isOn: $confirmDelete).labelsHidden()
            }
        }
    }
}

/// Which app this is, and where to read about it.
struct AboutSettings: View {
    var body: some View {
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] as? String ?? "") (\(info?["CFBundleVersion"] as? String ?? ""))"
        SettingsGroup(id: "about", title: "Carrier", footer: Copy.aboutRowCarrier(version: version)) {
            ForEach(aboutLinks(), id: \.url) { link in
                Link(destination: link.url) {
                    HStack {
                        Text(link.title).foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "arrow.up.right").foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                }
            }
        }
    }
}
