import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The Over SSH screen of the Server page, for a person with no Tailscale, as numbered steps: whether macOS's Remote Login is on (and a button to Sharing when it is not), the line that opens a tunnel from another device to this Mac's
/// server with the choice of how that device reaches the Mac (its Bonjour name, its address on the network, its tailnet name), the address to add once the tunnel is open, the token, and a command that tests it.
/// The tunnel takes its own port on the other device (`serverSSHLocalPort`). What lets it in is the token, always: a tunnel reaches the
/// server from this Mac itself, which is no device of Tailscale's.
struct ServerSSHView: View {
    private let model = ServerShareModel.shared
    @State private var host: String?
    private static let sharing = URL(string: "x-apple.systempreferences:com.apple.Sharing-Settings.extension")

    var body: some View {
        if let status = model.status, status.running, let listen = status.listen {
            let hosts = serverShareSSHHosts(localName: ProcessInfo.processInfo.hostName, lanAddress: lanIPv4Address(), tailnetName: status.tailscale.state == "Running" ? status.tailscale.dnsName : nil)
            let chosen = hosts.contains(host ?? "") ? host ?? "" : hosts.first ?? ""
            SettingsGroup(id: "ssh", title: Copy.serverGroupTunnel()) {
                remoteLogin
                if chosen.isEmpty == false {
                    let line = serverShareSSHCommand(user: NSUserName(), host: chosen, listen: listen)
                    SettingsTabRow(
                        id: "ssh-line", title: Copy.serverShareSSHTitle(), detail: line, mono: true, wrapsDetail: true, leading: AnyView(ServerStepTile(number: 2)),
                        titleAccessory: AnyView(InfoTip(text: Copy.serverShareSSHDetail(address: serverShareSSHAddress, port: String(serverSSHLocalPort))))
                    ) {
                        HStack(spacing: Tokens.Space.s8) {
                            if hosts.count > 1 {
                                ChoicePopUp(label: Copy.serverShareSSHHostName(), options: hosts.map { (value: $0, title: $0) }, selection: Binding(get: { chosen }, set: { host = $0 }))
                            }
                            ShareCopyButton { line }
                        }
                    }
                }
                SettingsTabRow(id: "ssh-address", title: Copy.serverShareSSHAddressTitle(), detail: Copy.serverShareSSHAddressDetail(), wrapsDetail: true, leading: AnyView(ServerStepTile(number: 3))) {
                    ShareValueWithCopy(value: serverShareSSHAddress, mono: true)
                }
                ServerTokenRow(step: 4)
            }
            SettingsGroup(id: "ssh-check", title: Copy.serverGroupTest()) {
                SettingsTabRow(
                    id: "ssh-test", title: Copy.serverShareTestTitle(), detail: serverShareTestCommand(token: "•••••"), first: true, mono: true, wrapsDetail: true,
                    leading: AnyView(ShareTile(tone: nil) { Glyph(.terminal, size: 18).foregroundStyle(.secondary) }),
                    titleAccessory: AnyView(InfoTip(text: Copy.serverShareTestInfo()))
                ) {
                    ShareCopyButton { model.tokenForCopy().map { serverShareTestCommand(token: $0) } }
                }
            }
        }
    }

    /// Remote Login: on or off, and the way to Sharing to change it (macOS asks an administrator and Full Disk Access to change it from outside it, so the switch itself stays there). With
    /// Tailscale running the row says it is not needed, so a person who only uses Tailscale knows they can turn it off.
    private var remoteLogin: some View {
        let on = model.remoteLogin == true
        let tailscale = model.status?.tailscale.state == "Running"
        let detail = on ? (tailscale ? Copy.serverShareRemoteLoginOnTailscale() : Copy.serverShareRemoteLoginOn()) : Copy.serverShareRemoteLoginOff()
        return SettingsTabRow(
            id: "ssh-remote-login", title: Copy.serverShareRemoteLoginTitle(), detail: detail, first: true, wrapsDetail: true,
            leading: AnyView(ServerStepTile(number: 1, tone: on ? .good : .pending)),
            titleAccessory: AnyView(InfoTip(text: Copy.serverShareRemoteLoginInfo()))
        ) {
            if model.remoteLogin != nil, let url = Self.sharing {
                if on {
                    Button { NSWorkspace.shared.open(url) } label: { Text(Copy.serverShareOpenSharing()) }.buttonStyle(CarrierButtonStyle())
                } else {
                    Button { NSWorkspace.shared.open(url) } label: { Text(Copy.serverShareOpenSharing()) }.buttonStyle(CarrierButtonStyle(.primary))
                }
            }
        }
    }
}
