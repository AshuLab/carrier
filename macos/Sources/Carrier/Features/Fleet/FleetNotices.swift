import CarrierCore
import CarrierUI
import SwiftUI

/// The detail of Fleet when its `engine.json` cannot be read: what the host said of the file, and the way to Settings, where the pages say the same under their title. The last good settings stay in use.
struct FleetInvalidView: View {
    let detail: String
    let openSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s14) {
            NoticeCard(symbol: .warningFilled, tint: .orange, title: Copy.fleetInvalidTitle(), detail: detail) {
                Button(action: openSettings) { Text(Copy.lifecycleOpenSettings()) }.buttonStyle(CarrierButtonStyle(.tinted))
            }
            .frame(maxWidth: 560)
            Spacer(minLength: Tokens.Space.none)
        }
        .padding(Tokens.Space.s24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// What a page of Settings' Fleet group (Watching, Roles, Identities, Behavior) shows while there is no `engine.json` to change: one line, and the button that opens the setup in the main window.
struct FleetNotSetUpView: View {
    var body: some View {
        EmptyStateView(
            icon: .send, title: Copy.fleetNotSetUpTitle(), line: Copy.fleetNotSetUpDetail(), action: (Copy.fleetNotSetUpAction(), { WindowController.shared.show(.carrier) }),
            actionStyle: .glass)
    }
}
