import CarrierCore
import CarrierUI
import SwiftUI

/// The Server page's Server code group, while the server is on and a phone can reach it: the QR of the link that adds this server on an iPhone, the link with Copy, and the Include token switch (off by default,
/// and off again when the page goes), which puts the token in both. A server that listens only on this Mac has no code, and the row says why. The link and its parts are `ServerCode`, the picture `serverCodeImage`
/// (both in CarrierCore, as the iPhone's onboarding reads them); the words are `Copy.serverCode*`.
struct ServerCodeGroup: View {
    private let model = ServerShareModel.shared
    private static let side: CGFloat = 132

    var body: some View {
        if let status = model.status, status.running {
            SettingsGroup(id: "code", title: Copy.serverGroupCode()) {
                if let code = status.code, let id = status.serverId {
                    let link = ServerCode(url: "ws://" + code.address, id: id, token: model.codeToken).link
                    SettingsTabRow(id: "code-qr", title: Copy.serverCodeTitle(), detail: Copy.serverCodeDetail(), first: true, wrapsDetail: true) {
                        QRCode(text: link, side: Self.side)
                    }
                    SettingsTabRow(id: "code-link", title: Copy.serverCodeLinkTitle(), detail: link, mono: true, wrapsDetail: true) {
                        ShareCopyButton { link }
                    }
                    SettingsTabRow(
                        id: "code-token", title: Copy.serverCodeTokenTitle(), detail: Copy.serverCodeTokenDetail(), wrapsDetail: true
                    ) {
                        Toggle(Copy.serverCodeTokenTitle(), isOn: Binding(get: { model.codeToken != nil }, set: { model.setIncludesToken($0) }))
                            .labelsHidden().toggleStyle(.switch)
                    }
                } else {
                    SettingsTabRow(id: "code-qr", title: Copy.serverCodeTitle(), detail: Copy.serverCodeLoopback(), first: true, wrapsDetail: true) {}
                }
            }
            .onDisappear { model.setIncludesToken(false) }
        }
    }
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
