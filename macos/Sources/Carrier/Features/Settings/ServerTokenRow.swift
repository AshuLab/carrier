import CarrierCore
import CarrierUI
import SwiftUI

/// The access token as a row of the Devices and Over SSH screens: dots until the eye shows it, and Copy; `renews` adds Regenerate…, which asks first. It is for SSH and for a device Tailscale does not vouch
/// for as the person's own.
struct ServerTokenRow: View {
    private let model = ServerShareModel.shared
    var step: Int?
    var first = false
    var renews = false
    @State private var confirming = false

    init(step: Int? = nil, first: Bool = false, renews: Bool = false) { (self.step, self.first, self.renews) = (step, first, renews) }

    var body: some View {
        SettingsTabRow(
            id: "token-value", title: Copy.serverShareTokenTitle(), detail: "", first: first, problem: renews ? model.tokenFailure : nil, leading: step.map { AnyView(ServerStepTile(number: $0)) } ?? AnyView(ShareTile(tone: nil) { Glyph(.lock, size: 18).foregroundStyle(.secondary) }),
            titleAccessory: AnyView(InfoTip(text: Copy.serverShareTokenDetail()))
        ) {
            HStack(spacing: Tokens.Space.s8) {
                Text(model.token ?? String(repeating: "•", count: 24)).scaledFont(12, design: .monospaced).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).frame(maxWidth: 220, alignment: .trailing)
                IconButton(icon: model.token == nil ? .eye : .eyeOff, name: model.token == nil ? Copy.serverShareShow() : Copy.serverShareHide()) {
                    if model.token == nil { model.loadToken() } else { model.hideToken() }
                }
                ShareCopyButton { model.tokenForCopy() }
                if renews { Button { confirming = true } label: { Text(Copy.serverTokenRenew()) }.buttonStyle(CarrierButtonStyle()).disabled(model.busy) }
            }
        }
        .onDisappear { model.hideToken() }
        .confirmationDialog(Copy.serverTokenRenewTitle(), isPresented: $confirming, titleVisibility: .visible) {
            Button(Copy.serverTokenRenewConfirm(), role: .destructive) { Task { await model.renewToken() } }
            Button(Copy.serverCancel(), role: .cancel) {}
        } message: { Text(Copy.serverTokenRenewMessage()) }
    }
}
