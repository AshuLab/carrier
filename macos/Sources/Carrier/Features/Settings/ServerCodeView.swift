import CarrierCore
import CarrierUI
import SwiftUI

/// The Mobile device screen of the Server page: the QR of the link that adds this server on a phone, the link with Copy, and the Include token switch (off by default, and off again when the screen goes), which
/// puts the token in both. A server that listens only on this Mac has no code: the row says why, and how Tailscale stands is under it. The link and its parts are `ServerCode`, the picture `serverCodeImage`
/// (both in CarrierCore, as the iPhone's onboarding reads them); the words are `Copy.serverCode*`.
struct ServerCodeView: View {
    private let model = ServerShareModel.shared
    private static let side: CGFloat = 176

    var body: some View {
        if let status = model.status {
            SettingsGroup(id: "code", title: Copy.serverGroupCode()) {
                if let code = status.code, let id = status.serverId {
                    let link = ServerCode(url: "ws://" + code.address, id: id, token: model.codeToken).link
                    VStack(spacing: Tokens.Space.s12) {
                        QRCode(text: link, side: Self.side)
                        Text(Copy.serverCodeDetail()).scaledFont(12).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .padding(.vertical, Tokens.Space.s16).frame(maxWidth: .infinity).settingsAnchored("code-qr")
                    SettingsTabRow(id: "code-link", title: Copy.serverCodeLinkTitle(), detail: link, mono: true, wrapsDetail: true, leading: tile(.link)) {
                        ShareCopyButton { link }
                    }
                    SettingsTabRow(
                        id: "code-token", title: Copy.serverCodeTokenTitle(), detail: Copy.serverCodeTokenDetail(), wrapsDetail: true, leading: tile(.lock)
                    ) {
                        Toggle(Copy.serverCodeTokenTitle(), isOn: Binding(get: { model.codeToken != nil }, set: { model.setIncludesToken($0) }))
                            .labelsHidden().toggleStyle(.switch)
                    }
                } else {
                    SettingsTabRow(id: "code-qr", title: Copy.serverCodeTitle(), detail: Copy.serverCodeLoopback(), first: true, wrapsDetail: true) {}
                }
            }
            .onDisappear { model.setIncludesToken(false) }
            if status.code == nil { ServerTailscaleGroup() }
        }
    }

    private func tile(_ icon: AppIcon) -> AnyView { AnyView(ShareTile(tone: nil) { Glyph(icon, size: 18).foregroundStyle(.secondary) }) }
}

/// A QR drawn as a sharp picture at `side` points on a white tile, whatever the appearance: a scanner reads dark on light.
private struct QRCode: View {
    let text: String
    let side: CGFloat
    @Environment(\.displayScale) private var scale

    var body: some View {
        if let image = serverCodeImage(text, side: Int(side * scale)) {
            Image(decorative: image, scale: scale)
                .interpolation(.none)
                .resizable()
                .frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.tile))
                .accessibilityLabel(Copy.serverCodeAccessibility())
        }
    }
}
