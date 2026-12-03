import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Style and theme › Style: whether a pane is Carrier's (blocks and a command line of its own) or a classic grid. It applies to the open panes at once.
struct TerminalStyleGroup: View {
    @AppStorage(Preference.terminalStyle) private var style

    private var styleOptions: [(value: TerminalStyleChoice, title: String, icon: AppIcon?)] {
        TerminalStyleChoice.allCases.map { (value: $0, title: $0.title(), icon: nil) }
    }

    var body: some View {
        SettingsGroup(id: "style", title: Copy.terminalSettingsStyle()) {
            SettingsTabRow(id: "terminal-style", title: Copy.terminalSettingsStyleRow(), detail: Copy.terminalSettingsStyleDetail(), first: true) {
                SegmentedChoice(options: styleOptions, selection: $style)
            }
        }
    }
}
