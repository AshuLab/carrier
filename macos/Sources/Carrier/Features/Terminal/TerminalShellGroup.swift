import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Shell and closing: the program new panes run, and the question before closing a pane that is running something.
/// The shell is fixed when a pane starts, so a change here is for the panes opened after it.
struct TerminalShellGroup: View {
    @AppStorage(Preference.terminalShellPath) private var shellPath
    @AppStorage(Preference.terminalConfirmCloseRunningProcess) private var confirmCloseRunningProcess
    @State private var draft = ""
    @State private var refusal: TerminalShellPathRefusal?
    @FocusState private var focused: Bool

    var body: some View {
        SettingsGroup(id: "shell-and-closing", title: Copy.terminalSettingsShell()) {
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
            SettingsTabRow(
                id: "confirm-before-closing-running-commands", title: Copy.terminalSettingsConfirm(),
                detail: Copy.terminalSettingsConfirmDetail()
            ) {
                Toggle(Copy.terminalSettingsConfirm(), isOn: $confirmCloseRunningProcess)
                    .labelsHidden().toggleStyle(.switch)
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
