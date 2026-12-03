import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Command line › Find bar (⌘F): the look of the find bar that opens over a pane with ⌘F, which the terminal package draws: what it is drawn on, and, behind "Fine tuning"
/// (`fineOpen`), its padding, corners, margin, spacing and widths. The link row opens Colors, where the match colours are. The subsection stays while the Command line screen is hidden,
/// because ⌘F works in both styles (`terminalSubsectionIsVisible`). `touched` is told the identifier of a row the person changes or focuses, which the page turns into the preview's
/// Search mode. Every change applies to the open panes at once.
struct TerminalFindGroup: View {
    @Binding var fineOpen: Bool
    var openColors: () -> Void = {}
    var touched: (String) -> Void = { _ in }
    @AppStorage(Preference.terminalFindMaterial) private var material
    @FocusState private var linkFocused: Bool

    var body: some View {
        SettingsGroup(id: "find", title: Copy.terminalSettingsFind(), footer: Copy.terminalSettingsFindFooter()) {
            // a pop-up does not report the keyboard focus, so only choosing a material moves the preview
            SettingsTabRow(id: "find-material", title: Copy.terminalLookFindMaterial(), detail: Copy.terminalLookFindMaterialDetail(), first: true) {
                ChoicePopUp(label: Copy.terminalLookFindMaterial(), options: TerminalFindMaterial.allCases.map { (value: $0, title: $0.title()) }, selection: $material)
            }
            .onChange(of: material) { touched("find-material") }
            SettingsTabRow(id: "find-colors", title: Copy.terminalSettingsFindColors(), detail: Copy.terminalSettingsFindColorsDetail()) {
                Button(Copy.terminalSettingsFindColorsOpen(), action: openColors)
                    .buttonStyle(SecondaryCapsuleButtonStyle()).controlSize(.small).focused($linkFocused)
            }
            .onChange(of: linkFocused) { if linkFocused { touched("find-colors") } }
            FineTuning(isOpen: $fineOpen) { TerminalLookRows(subsection: .find, fine: true, touched: touched) }
        }
    }
}
