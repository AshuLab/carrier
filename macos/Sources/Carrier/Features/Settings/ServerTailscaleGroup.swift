import CarrierCore
import CarrierUI
import SwiftUI

/// The Server page's Tailscale group: how Tailscale stands on this Mac and, while the server is on, the address another device adds. A device signed in to the same Tailscale account
/// needs no token (the server asks Tailscale whose it is), so this is the way to point a person to: with no Tailscale on the Mac it invites them to get the app and an account.
struct ServerTailscaleGroup: View {
    private let model = ServerShareModel.shared
    private static let download = URL(string: "https://tailscale.com/download")
    private static let signUp = URL(string: "https://login.tailscale.com/start")

    var body: some View {
        if let status = model.status {
            let state = ServerShareTailscale(status.tailscale)
            SettingsGroup(id: "tailscale", title: Copy.serverGroupTailscale(), footer: Copy.serverShareTailscaleFooter()) {
                row(state)
                if let address = serverShareAddress(status), status.tailscale.address == status.listen?.host {
                    SettingsTabRow(id: "tailscale-address", title: Copy.serverShareAddressTitle(), detail: Copy.serverShareAddressDetail(), wrapsDetail: true) {
                        ShareValueWithCopy(value: address, mono: true)
                    }
                }
            }
        }
    }

    @ViewBuilder private func row(_ state: ServerShareTailscale) -> some View {
        switch state {
        case .running(let name):
            SettingsTabRow(id: "tailscale-state", title: Copy.serverShareTailscaleTitle(), detail: Copy.serverShareTailscaleRunning(name: name), first: true) { EmptyView() }
        case .notInstalled:
            SettingsTabRow(id: "tailscale-state", title: Copy.serverShareTailscaleTitle(), detail: Copy.serverShareTailscaleMissing(), first: true, wrapsDetail: true) {
                HStack(spacing: Tokens.Space.s12) {
                    if let url = Self.download { Link(Copy.serverShareGetTailscale(), destination: url) }
                    if let url = Self.signUp { Link(Copy.serverShareTailscaleCreate(), destination: url) }
                }
            }
        case .signedOut:
            SettingsTabRow(id: "tailscale-state", title: Copy.serverShareTailscaleTitle(), detail: Copy.serverShareTailscaleSignedOut(), first: true, wrapsDetail: true) {
                if let url = Self.signUp { Link(Copy.serverShareTailscaleCreate(), destination: url) }
            }
        case .stopped:
            SettingsTabRow(id: "tailscale-state", title: Copy.serverShareTailscaleTitle(), detail: Copy.serverShareTailscaleStopped(), first: true, wrapsDetail: true) { EmptyView() }
        }
    }
}
