import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Input and scrollback: the Option key, copying on select and how much history a pane keeps.
struct TerminalInputGroup: View {
    @AppStorage(Preference.terminalInputOptionAsAlt) private var optionAsAlt
    @AppStorage(Preference.terminalInputCopyOnSelect) private var copyOnSelect
    @AppStorage(Preference.terminalScrollbackLimit) private var scrollbackLimitRaw

    private var scrollbackLimitSelection: Binding<TerminalScrollbackLimit> {
        Binding(
            get: { TerminalScrollbackLimit(rawValue: scrollbackLimitRaw) ?? TerminalSettings.defaultScrollbackLimit },
            set: { scrollbackLimitRaw = $0.rawValue }
        )
    }

    private var optionAsAltOptions: [(value: TerminalOptionAsAlt, title: String)] {
        TerminalOptionAsAlt.allCases.map { (value: $0, title: $0.title()) }
    }

    private var scrollbackLimitOptions: [(value: TerminalScrollbackLimit, title: String)] {
        TerminalScrollbackLimit.allCases.map { (value: $0, title: $0.title()) }
    }

    var body: some View {
        SettingsGroup(id: "input-and-scrollback", title: Copy.terminalSettingsInput()) {
            SettingsTabRow(
                id: "option-as-alt", title: Copy.terminalSettingsOptionAsAlt(),
                detail: Copy.terminalSettingsOptionAsAltDetail(),
                first: true
            ) {
                ChoicePopUp(label: Copy.terminalSettingsOptionAsAlt(), options: optionAsAltOptions, selection: $optionAsAlt)
            }
            SettingsTabRow(
                id: "copy-on-select", title: Copy.terminalSettingsCopyOnSelect(),
                detail: Copy.terminalSettingsCopyOnSelectDetail()
            ) {
                Toggle(Copy.terminalSettingsCopyOnSelect(), isOn: $copyOnSelect).labelsHidden().toggleStyle(.switch)
            }
            SettingsTabRow(
                id: "scrollback-limit", title: Copy.terminalSettingsScrollback(),
                detail: Copy.terminalSettingsScrollbackDetail()
            ) {
                ChoicePopUp(label: Copy.terminalSettingsScrollback(), options: scrollbackLimitOptions, selection: scrollbackLimitSelection)
            }
        }
    }
}
