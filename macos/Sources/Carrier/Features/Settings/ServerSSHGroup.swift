import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The Server page's SSH group: the line that opens a tunnel from another device to this Mac's server, for a person with no Tailscale. The tunnel arrives from this Mac's own address,
/// so what lets it in is the token (the Server page's Connect group shows it).
struct ServerSSHGroup: View {
    private let model = ServerShareModel.shared

    var body: some View {
        if let status = model.status {
            let line = status.running ? status.listen.map { serverShareSSHCommand(user: NSUserName(), host: status.tailscale.dnsName ?? ProcessInfo.processInfo.hostName, listen: $0) } : nil
            SettingsGroup(id: "ssh", title: Copy.serverGroupSSH(), footer: line == nil ? nil : status.listen.map { Copy.serverShareSSHDetail(port: String($0.port)) }) {
                if let line {
                    SettingsTabRow(id: "ssh-line", title: Copy.serverShareSSHTitle(), detail: line, first: true, mono: true, wrapsDetail: true) { ShareCopyButton { line } }
                } else {
                    SettingsTabRow(id: "ssh-line", title: Copy.serverShareSSHTitle(), detail: Copy.serverShareSSHOff(), first: true, wrapsDetail: true) { EmptyView() }
                }
            }
        }
    }
}
