import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Shell and new terminals › Shell: the program new panes run and Shell integration, which is the cause the "Turn on shell integration" button of the hidden
/// Blocks and Command line screens sets (the same key). The shell is fixed when a pane starts, so a change here is for the panes opened after it.
struct TerminalShellGroup: View {
    @AppStorage(Preference.terminalShellPath) private var shellPath
    @AppStorage(Preference.terminalShellIntegration) private var integration
    @State private var draft = ""
    @State private var refusal: TerminalShellPathRefusal?
    @FocusState private var focused: Bool

    var body: some View {
        SettingsGroup(id: "shell", title: Copy.terminalSettingsShellGroup(), footer: Copy.terminalSettingsNewOnly()) {
            SettingsTabRow(
                id: "shell-program", title: Copy.terminalSettingsShellProgram(),
                detail: Copy.terminalSettingsShellProgramDetail(),
                first: true,
                problem: refusal?.message()
            ) {
                TextField("", text: $draft, prompt: Text(Copy.terminalSettingsShellDefault()))
                    .settingsField(width: settingsSelectWidth, focused: $focused)
                    .writingToolsBehavior(.disabled)
                    .onSubmit(save)
                    .onChange(of: focused) { _, now in if now == false { save() } }
                    .onChange(of: draft) { refusal = nil }
                    .onKeyPress(.escape) { draft = shellPath ?? ""; focused = false; return .handled }
                    .accessibilityLabel(Copy.terminalSettingsShellProgram())
            }
            SettingsTabRow(id: "shell-integration", title: Copy.terminalSettingsIntegration(), detail: Copy.terminalSettingsIntegrationDetail(), wrapsDetail: true) {
                Toggle(Copy.terminalSettingsIntegration(), isOn: $integration).labelsHidden().toggleStyle(.switch)
            }
        }
        .onAppear { draft = shellPath ?? "" }
        .onChange(of: shellPath) { _, now in if focused == false { draft = now ?? "" } }
    }

    /// Stores what was typed when it is nothing (the login shell) or the path of a program; anything else is refused and the stored one stays.
    private func save() {
        switch TerminalSettings.checkShellPath(draft) {
        case .success(let path):
            shellPath = path
            draft = path ?? ""
            refusal = nil
        case .failure(let why):
            refusal = why
        }
    }
}
