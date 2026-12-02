import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Find: the look of the find bar that opens over a pane with ⌘F, which the terminal package draws: what it is drawn on, its padding, corners, margin, spacing and widths.
/// Every change applies to the open panes at once.
struct TerminalFindGroup: View {
    @AppStorage(Preference.terminalFindMaterial) private var material

    var body: some View {
        SettingsGroup(id: "find", title: Copy.terminalSettingsFind(), footer: Copy.terminalSettingsFindFooter()) {
            SettingsTabRow(id: "find-material", title: Copy.terminalLookFindMaterial(), detail: Copy.terminalLookFindMaterialDetail(), first: true) {
                ChoicePopUp(label: Copy.terminalLookFindMaterial(), options: TerminalFindMaterial.allCases.map { (value: $0, title: $0.title()) }, selection: $material)
            }
            TerminalLookRows(group: .find)
        }
    }
}
