import CarrierCore
import CarrierUI
import SwiftUI

/// The Server page's "Connect from another device" group: only the switch that turns the remote connection of this Mac's server on; the warning is in the ⓘ at its title. While it is on, the
/// groups under it say how to reach the server, in the order to recommend: `ServerTailscaleGroup`, `ServerSSHGroup`, `ServerTokenGroup`. The words are `Copy.serverShare*`, the rules
/// `ServerShare.swift`; what runs is `ServerShareModel`.
struct ServerShareGroup: View {
    private let model = ServerShareModel.shared

    var body: some View {
        let status = model.status
        SettingsGroup(id: "share", title: Copy.serverGroupShare()) {
            SettingsTabRow(
                id: "share-switch", title: Copy.serverShareTitle(), detail: switchDetail(status), first: true, problem: model.failure, titleAccessory: AnyView(InfoTip(text: Copy.serverShareFooter()))
            ) {
                if model.busy {
                    ProgressView().controlSize(.small).accessibilityLabel(Copy.serverShareWorking())
                } else {
                    Toggle(Copy.serverShareTitle(), isOn: Binding(get: { model.running }, set: { on in Task { await model.setSharing(on) } }))
                        .labelsHidden().toggleStyle(.switch).disabled(status == nil)
                }
            }
        }
        .task {
            while Task.isCancelled == false {
                await model.refresh()
                try? await Task.sleep(for: .seconds(10))
            }
        }
        .onDisappear { model.hideToken() }
    }

    private func switchDetail(_ status: ServerShareStatus?) -> String {
        // no status: the switch is off limits, and the line says why
        guard let status else { return model.unavailable ? Copy.serverShareNoCarrier() : Copy.serverStatusReading() }
        guard status.running, let listen = status.listen else { return Copy.serverShareOff() }
        return status.tailscale.address == listen.host ? Copy.serverShareOnTailscale() : Copy.serverShareOnLoopback()
    }
}
