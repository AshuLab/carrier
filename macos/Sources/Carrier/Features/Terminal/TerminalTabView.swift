import CarrierCore
import CarrierUI
import SwiftUI

/// Settings page for the embedded terminal, one view per group: style, appearance, colors, typography, fallback fonts, cursor, blocks, the command line, find, the list, panes, input, bell and safety, the shell, and new terminals.
/// A group is its own file, so the groups a later change adds do not grow this one.
struct TerminalTabView: View {
    var body: some View {
        SettingsPageBody(reset: { AppPreferences().reset(.terminal) }) {
            TerminalStyleGroup()
            TerminalAppearanceGroup()
            TerminalColorsGroup()
            TerminalTypographyGroup()
            TerminalFallbackFontsGroup()
            TerminalCursorGroup()
            TerminalBlocksGroup()
            TerminalCommandLineGroup()
            TerminalFindGroup()
            TerminalListGroup()
            TerminalPanesGroup()
            TerminalInputGroup()
            TerminalSafetyGroup()
            TerminalShellGroup()
            TerminalNewTerminalsGroup()
        }
    }
}
