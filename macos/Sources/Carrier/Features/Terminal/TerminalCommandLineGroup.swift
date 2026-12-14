import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Command line: which context chips show and in what order, the history, the autosuggestions and Tab completion, how tall the line grows, the look of the chips,
/// of the suggestion and the busy line, and of the history and completion lists, in five subsections (`TerminalSubsection`, in the table's order), each with its finer rows behind
/// "Advanced". `fine` says whether a subsection's disclosure is open, and `touched` is told the identifier of a row the person changes or focuses, which the page turns into the
/// preview's mode and simulations. The command line exists only in the Carrier style and where the shell has our hooks, which is why the screen shows only a notice (and the find
/// bar) elsewhere (`terminalScreenIsHidden`). Every change applies to the open panes at once.
struct TerminalCommandLineGroup: View {
    var fine: (TerminalSubsection) -> Binding<Bool>
    var touched: (String) -> Void = { _ in }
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
        SettingsGroup(id: "command-content", title: Copy.terminalSettingsCommandContent()) {
            SettingsTabRow(id: "context-chips", title: Copy.terminalSettingsChips(), detail: Copy.terminalSettingsChipsDetail(), first: true) { EmptyView() }
                .onChange(of: storedChips) { touched("context-chips") }
            ForEach(TerminalInputSettings.listed(shown), id: \.self) { chip in
                switch chip {
                case .nodeVersion: row(id: "chip-node-version", chip)
                case .directory: row(id: "chip-directory", chip)
                case .gitBranch: row(id: "chip-git-branch", chip)
                case .gitChanges: row(id: "chip-git-changes", chip)
                case .time: row(id: "chip-time", chip)
                }
            }
            toggleRow(id: "autosuggestions", Copy.terminalSettingsAutosuggestions(), Copy.terminalSettingsAutosuggestionsDetail(), $autosuggestions)
            toggleRow(id: "tab-completion", Copy.terminalSettingsCompletions(), Copy.terminalSettingsCompletionsDetail(), $completions)
            toggleRow(id: "stop-button", Copy.terminalSettingsStop(), Copy.terminalSettingsStopDetail(), $showStop)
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
        }
        SettingsGroup(id: "command-size", title: Copy.terminalSettingsCommandSize()) {
            TerminalLookRows(subsection: .commandSize, first: true, touched: touched)
        }
        SettingsGroup(id: "command-chips", title: Copy.terminalSettingsCommandChips()) {
            SettingsTabRow(id: "chip-weight", title: Copy.terminalLookChipWeight(), detail: Copy.terminalLookChipWeightDetail(), first: true) {
                ChoicePopUp(label: Copy.terminalLookChipWeight(), options: TerminalChipWeight.allCases.map { (value: $0, title: $0.title()) }, selection: $chipWeight)
            }
            .onChange(of: chipWeight) { touched("chip-weight") }
            TerminalLookRows(subsection: .commandChips, touched: touched)
            FineTuning(isOpen: fine(.commandChips)) { TerminalLookRows(subsection: .commandChips, fine: true, touched: touched) }
        }
        SettingsGroup(id: "suggestions-and-busy-line", title: Copy.terminalSettingsCommandSuggestions()) {
            TerminalLookRows(
                subsection: .suggestionsAndBusyLine, first: true,
                off: { $0 == "suggestion-opacity" && autosuggestions == false ? Copy.terminalSettingsSuggestionsOff() : nil }, touched: touched)
        }
        SettingsGroup(id: "history-and-completion-lists", title: Copy.terminalSettingsCommandLists()) {
            TerminalLookRows(subsection: .historyAndCompletionLists, first: true, off: listOff, touched: touched)
            FineTuning(isOpen: fine(.historyAndCompletionLists)) { TerminalLookRows(subsection: .historyAndCompletionLists, fine: true, touched: touched) }
        }
    }

    private func listOff(_ id: String) -> String? {
        switch id {
        case "history-menu-matches", "history-file-size": history.wrappedValue == 0 ? Copy.terminalSettingsHistoryIsOff() : nil
        case "completion-limit": completions ? nil : Copy.terminalSettingsCompletionsOff()
        default: nil
        }
    }

    private func toggleRow(id: String, _ title: String, _ detail: String, _ isOn: Binding<Bool>) -> some View {
        TerminalToggleRow(id: id, title: title, detail: detail, isOn: isOn, touched: { touched(id) })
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
