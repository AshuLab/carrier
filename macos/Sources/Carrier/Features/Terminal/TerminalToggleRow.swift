import CarrierUI
import SwiftUI

/// A switch row that tells `touched` when the person changes it or it gets the keyboard focus, never when the pointer is over it.
struct TerminalToggleRow: View {
    let id: String
    let title: String
    let detail: String
    @Binding var isOn: Bool
    var first = false
    var touched: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        SettingsTabRow(id: id, title: title, detail: detail, first: first) {
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch).focused($focused)
        }
        .onChange(of: focused) { if focused { touched() } }
        .onChange(of: isOn) { touched() }
    }
}
