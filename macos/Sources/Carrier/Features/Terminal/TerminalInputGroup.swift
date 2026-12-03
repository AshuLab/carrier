import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Input and panes: its Keyboard and mouse subsection (the Option key, copying on select, the mouse, the words a double click selects and how far the wheel scrolls)
/// and its Memory one (how much history a pane keeps); the Panes subsection is `TerminalPanesGroup`.
struct TerminalInputGroup: View {
    @AppStorage(Preference.terminalInputOptionAsAlt) private var optionAsAlt
    @AppStorage(Preference.terminalInputCopyOnSelect) private var copyOnSelect
    @AppStorage(Preference.terminalScrollbackLimit) private var scrollbackLimitRaw
    @AppStorage(Preference.terminalInputProgramsUseMouse) private var programsUseMouse
    @AppStorage(Preference.terminalInputWordSeparators) private var wordSeparators
    @State private var draft = ""
    @FocusState private var focused: Bool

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
        SettingsGroup(id: "keyboard-and-mouse", title: Copy.terminalSettingsKeyboardAndMouse()) {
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
                id: "programs-use-mouse", title: Copy.terminalSettingsProgramsUseMouse(),
                detail: Copy.terminalSettingsProgramsUseMouseDetail()
            ) {
                Toggle(Copy.terminalSettingsProgramsUseMouse(), isOn: $programsUseMouse).labelsHidden().toggleStyle(.switch)
            }
            SettingsTabRow(
                id: "word-separators", title: Copy.terminalSettingsWordSeparators(),
                detail: Copy.terminalSettingsWordSeparatorsDetail(), wrapsDetail: true
            ) {
                TextField("", text: $draft)
                    .settingsField(width: settingsSelectWidth, focused: $focused)
                    .writingToolsBehavior(.disabled)
                    .autocorrectionDisabled()
                    .onSubmit(save)
                    .onChange(of: focused) { _, now in if now == false { save() } }
                    .onKeyPress(.escape) { draft = wordSeparators; focused = false; return .handled }
                    .accessibilityLabel(Copy.terminalSettingsWordSeparators())
            }
            TerminalLookRows(subsection: .keyboardAndMouse)
        }
        SettingsGroup(id: "memory", title: Copy.terminalSettingsMemory()) {
            SettingsTabRow(
                id: "scrollback-limit", title: Copy.terminalSettingsScrollback(),
                detail: Copy.terminalSettingsScrollbackDetail(),
                first: true
            ) {
                ChoicePopUp(label: Copy.terminalSettingsScrollback(), options: scrollbackLimitOptions, selection: scrollbackLimitSelection)
            }
        }
        .onAppear { draft = wordSeparators }
        .onChange(of: wordSeparators) { _, now in if focused == false { draft = now } }
    }

    /// Keeps what was typed by the rule (`TerminalWordSeparators.normalized`): each Unicode scalar once, no blanks, at most 64 scalars; an empty text is kept, and means only blanks end a word.
    private func save() {
        let kept = TerminalWordSeparators.normalized(draft)
        wordSeparators = kept
        draft = kept
    }
}
