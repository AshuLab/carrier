import CarrierCore
import CarrierUI
import SwiftUI

/// The Server page's "Connect from another device" group: the one switch that turns the remote connection of this Mac's server on, and the token that lets in a device Tailscale does
/// not vouch for and the ones that come through SSH. How to reach it is in the groups under it (`ServerTailscaleGroup`, `ServerSSHGroup`). The words are `Copy.serverShare*`, the rules
/// `ServerShare.swift`; what runs is `ServerShareModel`.
struct ServerShareGroup: View {
    private let model = ServerShareModel.shared

    var body: some View {
        let status = model.status
        SettingsGroup(id: "share", title: Copy.serverGroupShare(), footer: Copy.serverShareFooter()) {
            SettingsTabRow(id: "share-switch", title: Copy.serverShareTitle(), detail: switchDetail(status), first: true, problem: model.failure) {
                if model.busy {
                    ProgressView().controlSize(.small).accessibilityLabel(Copy.serverShareWorking())
                } else {
                    Toggle(Copy.serverShareTitle(), isOn: Binding(get: { model.running }, set: { on in Task { await model.setSharing(on) } }))
                        .labelsHidden().toggleStyle(.switch).disabled(status == nil)
                }
            }
            if status?.running == true {
                SettingsTabRow(id: "share-token", title: Copy.serverShareTokenTitle(), detail: Copy.serverShareTokenDetail(), wrapsDetail: true) { tokenControl }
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
        guard let status, status.running, let listen = status.listen else { return Copy.serverShareOff() }
        return status.tailscale.address == listen.host ? Copy.serverShareOnTailscale() : Copy.serverShareOnLoopback()
    }

    /// The token as dots until it is shown, with Show or Hide and Copy; it is read from its file only when shown or copied.
    private var tokenControl: some View {
        HStack(spacing: Tokens.Space.s8) {
            Text(model.token ?? String(repeating: "•", count: 24)).scaledFont(12, design: .monospaced).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).frame(maxWidth: 220, alignment: .trailing)
            Button { if model.token == nil { model.loadToken() } else { model.hideToken() } } label: { Text(model.token == nil ? Copy.serverShareShow() : Copy.serverShareHide()) }
                .buttonStyle(SecondaryCapsuleButtonStyle())
            ShareCopyButton { copyToken() }
        }
    }

    private func copyToken() -> String? {
        let wasHidden = model.token == nil
        if wasHidden { model.loadToken() }
        defer { if wasHidden { model.hideToken() } }
        return model.token
    }
}
