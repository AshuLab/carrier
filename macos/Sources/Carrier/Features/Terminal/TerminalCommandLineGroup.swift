import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Command line: which context chips show and in what order, the history, the autosuggestions and Tab completion, the look of the chips and of the history and completions list, and how tall the command line grows.
/// The command line exists only in the Carrier style and where the shell has our hooks, so the footer says the group has no effect elsewhere.
/// Every change applies to the open panes at once.
struct TerminalCommandLineGroup: View {
    @AppStorage(Preference.terminalInputChips) private var storedChips
    @AppStorage(Preference.terminalInputHistorySize) private var historySize
    @AppStorage(Preference.terminalInputAutosuggestions) private var autosuggestions
    @AppStorage(Preference.terminalInputCompletions) private var completions
    @AppStorage(Preference.terminalInputShowStop) private var showStop
    @AppStorage(Preference.terminalInputChipWeight) private var chipWeight
    @State private var unparsable: Set<String> = []

    private var shown: [TerminalContextChip] { TerminalInputSettings.chips(from: storedChips) }

    private func save(_ chips: [TerminalContextChip]) { storedChips = TerminalInputSettings.stored(chips) }

    private var history: Binding<Int> {
        Binding(get: { TerminalInputSettings.clampHistorySize(historySize) }, set: { historySize = TerminalInputSettings.clampHistorySize($0) })
    }

    var body: some View {
        SettingsGroup(id: "command-line", title: Copy.terminalSettingsCommandLine(), footer: Copy.terminalSettingsCommandLineFooter()) {
            SettingsTabRow(id: "context-chips", title: Copy.terminalSettingsChips(), detail: Copy.terminalSettingsChipsDetail(), first: true) { EmptyView() }
            ForEach(TerminalInputSettings.listed(shown), id: \.self) { chip in
                switch chip {
                case .nodeVersion: row(id: "chip-node-version", chip)
                case .directory: row(id: "chip-directory", chip)
                case .gitBranch: row(id: "chip-git-branch", chip)
                case .gitChanges: row(id: "chip-git-changes", chip)
                case .time: row(id: "chip-time", chip)
                }
            }
            SettingsTabRow(
                id: "history-size", title: Copy.terminalSettingsHistory(), detail: Copy.terminalSettingsHistoryDetail(),
                problem: unparsable.isEmpty
                    ? nil
                    : Copy.terminalSettingsHistoryProblem(low: TerminalInputSettings.historySizeRange.lowerBound, high: TerminalInputSettings.historySizeRange.upperBound)
            ) {
                HStack(spacing: Tokens.Space.s6) {
                    NumberField(
                        key: Copy.terminalSettingsHistory(), value: history, unparsable: $unparsable,
                        parse: { Int($0).flatMap { TerminalInputSettings.historySizeRange.contains($0) ? $0 : nil } }, format: { String($0) },
                        // a click moves by a thousand, and stops at the end of the range
                        step: { value, direction in
                            let next = TerminalInputSettings.clampHistorySize(value + direction * 1000)
                            return next == value ? nil : next
                        })
                    Text(Copy.terminalSettingsHistoryUnit(count: history.wrappedValue)).scaledFont(11).foregroundStyle(.secondary)
                }
            }
            SettingsTabRow(id: "autosuggestions", title: Copy.terminalSettingsAutosuggestions(), detail: Copy.terminalSettingsAutosuggestionsDetail()) {
                Toggle(Copy.terminalSettingsAutosuggestions(), isOn: $autosuggestions).labelsHidden().toggleStyle(.switch)
            }
            SettingsTabRow(id: "tab-completion", title: Copy.terminalSettingsCompletions(), detail: Copy.terminalSettingsCompletionsDetail()) {
                Toggle(Copy.terminalSettingsCompletions(), isOn: $completions).labelsHidden().toggleStyle(.switch)
            }
            SettingsTabRow(id: "stop-button", title: Copy.terminalSettingsStop(), detail: Copy.terminalSettingsStopDetail()) {
                Toggle(Copy.terminalSettingsStop(), isOn: $showStop).labelsHidden().toggleStyle(.switch)
            }
            TerminalLookRows(group: .commandLine)
            SettingsTabRow(id: "chip-weight", title: Copy.terminalLookChipWeight(), detail: Copy.terminalLookChipWeightDetail()) {
                ChoicePopUp(label: Copy.terminalLookChipWeight(), options: TerminalChipWeight.allCases.map { (value: $0, title: $0.title()) }, selection: $chipWeight)
            }
            TerminalLookRows(group: .chips)
            TerminalLookRows(group: .menu)
        }
    }

    /// A chip: its switch, and the arrows that move it among the ones that show (a chip that is off does not move).
    private func row(id: String, _ chip: TerminalContextChip) -> some View {
        let on = shown.contains(chip)
        let name = chip.title()
        return SettingsTabRow(id: id, title: name, detail: chip.detail()) {
            HStack(spacing: Tokens.Space.s6) {
                IconButton(
                    icon: .arrowUp, name: Copy.terminalSettingsChipMoveUp(chip: name), enabled: on && shown.first != chip,
                    why: on ? nil : Copy.terminalSettingsChipMoveOff()
                ) { save(TerminalInputSettings.moving(chip, by: -1, in: shown)) }
                IconButton(
                    icon: .arrowDown, name: Copy.terminalSettingsChipMoveDown(chip: name), enabled: on && shown.last != chip,
                    why: on ? nil : Copy.terminalSettingsChipMoveOff()
                ) { save(TerminalInputSettings.moving(chip, by: 1, in: shown)) }
                Toggle(name, isOn: Binding(get: { on }, set: { _ in save(TerminalInputSettings.toggling(chip, in: shown)) }))
                    .labelsHidden().toggleStyle(.switch)
            }
        }
    }
}
