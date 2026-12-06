import CarrierCore
import CarrierUI
import SwiftUI

/// The Server page's Startup group: one switch, "Keep the server running", that has the server start when the person logs in and again if it crashes (the login job of `carrier server install`),
/// so another device can connect without the app open. The row says whether it is on, waiting for Tailscale to come up before it listens, or on and not running.
struct ServerStartupGroup: View {
    private let model = ServerShareModel.shared

    var body: some View {
        if let status = model.status {
            let state = ServerStartupState(status)
            SettingsGroup(id: "startup", title: Copy.serverGroupStartup()) {
                SettingsTabRow(
                    id: "startup-switch", title: Copy.serverStartupTitle(), detail: detail(state), first: true, wrapsDetail: true, titleAccessory: AnyView(InfoTip(text: Copy.serverStartupInfo()))
                ) {
                    if model.busy {
                        ProgressView().controlSize(.small).accessibilityLabel(Copy.serverShareWorking())
                    } else {
                        Toggle(Copy.serverStartupTitle(), isOn: Binding(get: { state != .off }, set: { on in Task { await model.setStartup(on) } })).labelsHidden().toggleStyle(.switch)
                    }
                }
            }
        }
    }

    private func detail(_ state: ServerStartupState) -> String {
        switch state {
        case .off: Copy.serverStartupOff()
        case .on: Copy.serverStartupOn()
        case .waitingForTailscale: Copy.serverStartupWaiting()
        case .notRunning: Copy.serverStartupNotRunning()
        }
    }
}
