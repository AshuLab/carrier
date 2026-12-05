import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The Server page's SSH group: the line that opens a tunnel from another device to this Mac's server, for a person with no Tailscale. The tunnel arrives from this Mac's own address,
/// so what lets it in is the token (the Token group under it).
struct ServerSSHGroup: View {
    private let model = ServerShareModel.shared

    var body: some View {
        if let status = model.status, status.running {
            SettingsGroup(id: "ssh", title: Copy.serverGroupSSH()) {
                if let listen = status.listen {
                    let line = serverShareSSHCommand(user: NSUserName(), host: status.tailscale.dnsName ?? ProcessInfo.processInfo.hostName, listen: listen)
                    SettingsTabRow(
                        id: "ssh-line", title: Copy.serverShareSSHTitle(), detail: line, first: true, mono: true, wrapsDetail: true,
                        titleAccessory: AnyView(InfoTip(text: Copy.serverShareSSHDetail(port: String(listen.port))))
                    ) { ShareCopyButton { line } }
                }
            }
        }
    }
}
