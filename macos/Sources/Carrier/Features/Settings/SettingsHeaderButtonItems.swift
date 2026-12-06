import CarrierCore
import CarrierUI
import SwiftUI

/// The toolbar items of a screen that has several actions (Watching's Check now and Watch a project…): each on its own glass capsule, the toolbar's own glass hidden.
/// It is a toolbar content of its own so that the window's toolbar stays small enough for the compiler to type-check, and it has a slot for each button
/// (`slots`) because a `ForEach` of toolbar items is not toolbar content in every SDK the app is built with.
struct SettingsHeaderButtonItems: ToolbarContent {
    static let slots = 2
    let buttons: SettingsHeaderButtons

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

    /// The toolbar draws no gap between items that hide their own glass: a pill with another after it gives the room itself.
    private func pill(_ button: SettingsHeaderButton, beforeAnother: Bool) -> some View {
        ToolbarPillButton(title: button.title, icon: button.icon, spinning: button.spinning) { buttons.run(button.title) }
            .disabled(button.enabled == false)
            .help(button.help.isEmpty ? button.title : button.help)
            .glassEffect(.regular, in: .capsule)
            .padding(.trailing, beforeAnother ? Tokens.Space.s8 : Tokens.Space.none)
    }
}
