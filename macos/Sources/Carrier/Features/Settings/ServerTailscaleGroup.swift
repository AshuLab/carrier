import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The Server page's Tailscale group, first of the ways in while the server is on and the one to recommend: one row with Tailscale's mark, how it stands, and the address another device adds. A device
/// signed in to the same account needs no token (the server asks `tailscale whois` whose it is). With no Tailscale on the Mac the row invites the person to get the app and an account.
struct ServerTailscaleGroup: View {
    /// Opens the Mobile device screen; nil on that screen, which shows only how Tailscale stands.
    var mobile: (() -> Void)?
    @Environment(\.pieceTheme) private var theme
    private let model = ServerShareModel.shared
    private static let download = URL(string: "https://tailscale.com/download")
    private static let signUp = URL(string: "https://login.tailscale.com/start")

    var body: some View {
        if let status = model.status, status.running {
            let state = ServerShareTailscale(status.tailscale)
            SettingsGroup(id: "tailscale", title: Copy.serverGroupTailscale(), accessory: { recommended }) {
                SettingsTabRow(
                    id: "tailscale-state", title: Copy.serverShareTailscaleTitle(), detail: detail(state, status: status), first: true, wrapsDetail: true,
                    leading: AnyView(ShareTile(tone: tone(state)) { TailscaleMark(dimmed: state != .running) }),
                    titleAccessory: AnyView(InfoTip(text: Copy.serverShareTailscaleFooter()))
                ) { control(state, status: status) }
                if let mobile {
                    NavigationRow(
                        id: "mobile", title: Copy.serverMobileTitle(), detail: status.code == nil ? Copy.serverMobileNeedsTailscale() : Copy.serverMobileDetail(),
                        leading: ShareTile(tone: nil) { Glyph(.phone, size: 18).foregroundStyle(.secondary) }, action: mobile
                    ) {}
                }
            }
        }
    }

    private var recommended: some View {
        Badge(Copy.serverShareRecommended(), tone: .accent)
    }

    private func listening(_ status: ServerShareStatus) -> Bool { status.tailscale.address == status.listen?.host }

    private func tone(_ state: ServerShareTailscale) -> ServerTone? {
        switch state {
        case .running: .good
        case .signedOut, .stopped: .pending
        case .notInstalled: nil
        }
    }

    private func detail(_ state: ServerShareTailscale, status: ServerShareStatus) -> String {
        switch state {
        case .running:
            // with the login job installed it decides where the server listens, so that is the switch to turn
            if listening(status) { Copy.serverShareTailscaleConnected() }
            else if status.startup?.installed == true { Copy.serverShareTailscaleNotListeningStartup() }
            else { Copy.serverShareTailscaleNotListening() }
        case .notInstalled: Copy.serverShareTailscaleMissing()
        case .signedOut: Copy.serverShareTailscaleSignedOut()
        case .stopped: Copy.serverShareTailscaleStopped()
        }
    }

    @ViewBuilder private func control(_ state: ServerShareTailscale, status: ServerShareStatus) -> some View {
        switch state {
        case .running:
            if let address = serverShareAddress(status), listening(status) { ShareValueWithCopy(value: address, mono: true) }
        case .notInstalled:
            HStack(spacing: Tokens.Space.s6) {
                link(Copy.serverShareGetTailscale(), Self.download, primary: true)
                link(Copy.serverShareTailscaleCreate(), Self.signUp, primary: false)
            }
        case .signedOut:
            link(Copy.serverShareTailscaleCreate(), Self.signUp, primary: false)
        case .stopped:
            EmptyView()
        }
    }

    @ViewBuilder private func link(_ title: String, _ url: URL?, primary: Bool) -> some View {
        if let url {
            if primary {
                Button { NSWorkspace.shared.open(url) } label: { Text(title) }.buttonStyle(CarrierButtonStyle(.primary))
            } else {
                Button { NSWorkspace.shared.open(url) } label: { Text(title) }.buttonStyle(CarrierButtonStyle())
            }
        }
    }
}
