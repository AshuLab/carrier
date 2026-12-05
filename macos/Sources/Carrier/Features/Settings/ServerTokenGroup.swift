import CarrierCore
import CarrierUI
import SwiftUI

/// The Server page's Token group, last and only while the server is on: the token as dots until the eye shows it, and Copy. It is for SSH and for a device Tailscale does not vouch for as the person's own.
struct ServerTokenGroup: View {
    private let model = ServerShareModel.shared

    var body: some View {
        if model.running {
            SettingsGroup(id: "token", title: Copy.serverShareTokenTitle()) {
                SettingsTabRow(id: "token-value", title: Copy.serverShareTokenTitle(), detail: "", first: true, titleAccessory: AnyView(InfoTip(text: Copy.serverShareTokenDetail()))) {
                    HStack(spacing: Tokens.Space.s8) {
                        Text(model.token ?? String(repeating: "•", count: 24)).scaledFont(12, design: .monospaced).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).frame(maxWidth: 220, alignment: .trailing)
                        IconButton(icon: model.token == nil ? .eye : .eyeOff, name: model.token == nil ? Copy.serverShareShow() : Copy.serverShareHide()) {
                            if model.token == nil { model.loadToken() } else { model.hideToken() }
                        }
                        ShareCopyButton { copyToken() }
                    }
                }
            }
        }
    }

    /// Read from its file only for the copy, and hidden again if it was.
    private func copyToken() -> String? {
        let wasHidden = model.token == nil
        if wasHidden { model.loadToken() }
        defer { if wasHidden { model.hideToken() } }
        return model.token
    }
}
