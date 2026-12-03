import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › New terminals: the folder a terminal starts in, the variables added to and taken out of its environment, and the shell integration.
/// A shell is fixed when its pane starts, so every row here is for the panes opened after the change.
/// What is typed is checked when the person leaves the field: a value that is not valid is refused with a message in the row and is not stored.
struct TerminalNewTerminalsGroup: View {
    @AppStorage(Preference.terminalShellStartFolder) private var startFolder
    @AppStorage(Preference.terminalShellEnvironment) private var environment
    @AppStorage(Preference.terminalShellUnsetEnvironment) private var unsetEnvironment
    @AppStorage(Preference.terminalShellIntegration) private var integration
    @State private var folderDraft = ""
    @State private var folderRefusal: TerminalShellRefusal?
    @FocusState private var folderFocused: Bool

    var body: some View {
        SettingsGroup(id: "new-terminals", title: Copy.terminalSettingsNewTerminals()) {
            SettingsTabRow(
                id: "start-folder", title: Copy.terminalSettingsStartFolder(), detail: Copy.terminalSettingsStartFolderDetail(),
                first: true, problem: folderRefusal?.message(), wrapsDetail: true
            ) {
                TextField("", text: $folderDraft, prompt: Text(Copy.terminalSettingsStartFolderPlaceholder()))
                    .settingsField(width: settingsSelectWidth, focused: $folderFocused)
                    .writingToolsBehavior(.disabled)
                    .onSubmit(saveFolder)
                    .onChange(of: folderFocused) { _, now in if now == false { saveFolder() } }
                    .onChange(of: folderDraft) { folderRefusal = nil }
                    .onKeyPress(.escape) { folderDraft = startFolder ?? ""; folderFocused = false; return .handled }
                    .accessibilityLabel(Copy.terminalSettingsStartFolder())
            }
            TerminalVariablesRow(
                id: "environment", title: Copy.terminalSettingsEnvironment(), detail: Copy.terminalSettingsEnvironmentDetail(),
                label: Copy.terminalSettingsEnvironmentLabel(), stored: $environment,
                check: { if case .failure(let why) = TerminalShellEnvironment.parse($0) { why } else { nil } }
            )
            TerminalVariablesRow(
                id: "removed-variables", title: Copy.terminalSettingsUnsetEnvironment(), detail: Copy.terminalSettingsUnsetEnvironmentDetail(),
                label: Copy.terminalSettingsUnsetEnvironmentLabel(), stored: $unsetEnvironment,
                check: { if case .failure(let why) = TerminalShellEnvironment.parseRemoved($0) { why } else { nil } }
            )
            SettingsTabRow(id: "shell-integration", title: Copy.terminalSettingsIntegration(), detail: Copy.terminalSettingsIntegrationDetail()) {
                Toggle(Copy.terminalSettingsIntegration(), isOn: $integration).labelsHidden().toggleStyle(.switch)
            }
        }
        .onAppear { folderDraft = startFolder ?? "" }
        .onChange(of: startFolder) { _, now in if folderFocused == false { folderDraft = now ?? "" } }
    }

    /// Stores what was typed when it is nothing (the home folder) or the path of a folder that exists; anything else is refused and the stored one stays.
    private func saveFolder() {
        switch TerminalSettings.checkStartFolder(folderDraft) {
        case .success(let path):
            startFolder = path
            folderDraft = path ?? ""
            folderRefusal = nil
        case .failure(let why):
            folderRefusal = why
        }
    }
}

/// A row of lines of text (the environment, the removed variables): a box of several lines that is stored as the person leaves it.
/// `check` says what is wrong with the text, if anything; a text that passes is stored as `normalized` has it (nothing is stored for an empty one), and one that does not stays in the box with its message under it.
private struct TerminalVariablesRow: View {
    let id: String
    let title: String
    let detail: String
    let label: String
    @Binding var stored: String?
    let check: (String) -> TerminalShellRefusal?
    @State private var draft = ""
    @State private var refusal: TerminalShellRefusal?
    @FocusState private var focused: Bool

    var body: some View {
        SettingsStackedRow(id: id, title: title, detail: detail) {
            VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                TextEditor(text: $draft)
                    .scaledFont(12, design: .monospaced).scrollContentBackground(.hidden).frame(height: 72).settingsField()
                    .environment(\.settingsInvalid, refusal != nil)
                    .writingToolsBehavior(.disabled).focused($focused)
                    .onChange(of: focused) { _, now in if now == false { save() } }
                    .onChange(of: draft) { refusal = nil }
                    .accessibilityLabel(label)
                if let refusal { ProblemLine(text: refusal.message()) }
            }
        }
        .onAppear { draft = stored ?? "" }
        .onChange(of: stored) { _, now in if focused == false { draft = now ?? "" } }
    }

    private func save() {
        if let why = check(draft) {
            refusal = why
            return
        }
        let text = TerminalShellEnvironment.normalized(draft)
        stored = text.isEmpty ? nil : text
        draft = text
        refusal = nil
    }
}
