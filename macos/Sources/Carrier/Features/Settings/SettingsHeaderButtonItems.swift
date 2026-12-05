import CarrierUI
import SwiftUI

/// The toolbar items of a screen that has several actions (Watching's Check now and Watch a project…): each on its own glass capsule, the toolbar's own glass hidden.
/// It is a toolbar content of its own so that the window's toolbar stays small enough for the compiler to type-check.
struct SettingsHeaderButtonItems: ToolbarContent {
    let buttons: SettingsHeaderButtons

    var body: some ToolbarContent {
        ForEach(buttons.buttons, id: \.title) { button in
            ToolbarItem(placement: .primaryAction) { pill(button) }
                .sharedBackgroundVisibility(.hidden)
        }
    }

    private func pill(_ button: SettingsHeaderButton) -> some View {
        ToolbarPillButton(title: button.title, icon: button.icon, spinning: button.spinning) { buttons.run(button.title) }
            .disabled(button.enabled == false)
            .help(button.help.isEmpty ? button.title : button.help)
            .glassEffect(.regular, in: .capsule)
    }
}
