import CarrierCore
import CarrierUI
import SwiftUI

/// Settings page for the embedded terminal, one view per group: style, appearance, typography, cursor, blocks, the command line, the list, panes, input and the shell.
/// A group is its own file, so the groups a later change adds do not grow this one.
struct TerminalTabView: View {
    var body: some View {
        SettingsPageBody(reset: { AppPreferences().reset(.terminal) }) {
            TerminalStyleGroup()
            TerminalAppearanceGroup()
            TerminalTypographyGroup()
            TerminalCursorGroup()
            TerminalBlocksGroup()
            TerminalCommandLineGroup()
            TerminalListGroup()
            TerminalPanesGroup()
            TerminalInputGroup()
            TerminalShellGroup()
        }
    }
}
