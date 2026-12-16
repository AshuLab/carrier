import CarrierCore
import CarrierUI
import SwiftUI

/// The Server page's Startup group: when the app starts This Mac's server (`serverStartOnOpen`) and whether a login job keeps it running (`Keep the server running`,
/// `carrier server install`), so another device can connect without the app open.
struct ServerStartupGroup: View {
    private let model = ServerShareModel.shared
    @AppStorage(Preference.serverStartOnOpen) private var serverStartOnOpen

    var body: some View {
        let appStart = serverStartOnOpenRow()
        SettingsGroup(id: "startup", title: Copy.serverGroupStartup()) {
            SettingsTabRow(id: appStart.id.rawValue, title: appStart.title, detail: appStart.detail, first: true) {
                Toggle(appStart.title, isOn: $serverStartOnOpen).labelsHidden().toggleStyle(.switch)
            }
            if let status = model.status {
                let state = ServerStartupState(status)
                SettingsTabRow(
                    id: "startup-switch", title: Copy.serverStartupTitle(), detail: detail(state), problem: model.startupFailure, wrapsDetail: true, titleAccessory: AnyView(InfoTip(text: Copy.serverStartupInfo()))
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
