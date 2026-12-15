import CarrierCore
import CarrierUI
import SwiftUI

/// The toolbar items of a screen that has several actions (Watching's Check now and Watch a project…): each on its own glass capsule, the toolbar's own glass hidden.
/// It is a toolbar content of its own so that the window's toolbar stays small enough for the compiler to type-check, and it has a slot for each button
/// (`slots`) because a `ForEach` of toolbar items is not toolbar content in every SDK the app is built with.
struct SettingsHeaderButtonItems: ToolbarContent {
    static let slots = 2
    let buttons: SettingsHeaderButtons
    @Environment(\.pieceTheme) private var theme

    var body: some ToolbarContent {
        slot(0)
        slot(1)
    }

    @ToolbarContentBuilder private func slot(_ index: Int) -> some ToolbarContent {
        if buttons.buttons.indices.contains(index) {
            ToolbarItem(placement: .primaryAction) { pill(buttons.buttons[index], beforeAnother: buttons.buttons.indices.contains(index + 1)) }
                .sharedBackgroundVisibility(.hidden)
        }
    }

    /// The toolbar draws no gap between items that hide their own glass, nor one at the window's edge: a pill gives the room itself, 8 pt before another and `Tokens.Space.s10` after the last.
    private func pill(_ button: SettingsHeaderButton, beforeAnother: Bool) -> some View {
        pillFace(button)
            .disabled(button.enabled == false)
            .help(button.help.isEmpty ? button.title : button.help)
            .padding(.trailing, beforeAnother ? Tokens.Space.s8 : Tokens.Space.s10)
    }

    /// The accent glass pill for the main action, the plain glass one for the rest.
    @ViewBuilder private func pillFace(_ button: SettingsHeaderButton) -> some View {
        if button.primary {
            Button { buttons.run(button.title) } label: { buttonWords(button.title, icon: button.icon, size: 11) }.buttonStyle(.carrier(.glass, size: .regular))
        } else {
            ToolbarPillButton(title: button.title, icon: button.icon, spinning: button.spinning, iconTint: button.active ? theme.accent : nil) { buttons.run(button.title) }
                .glassSurface(in: .capsule)
                .accessibilityAddTraits(button.active ? .isSelected : [])
        }
    }
}
