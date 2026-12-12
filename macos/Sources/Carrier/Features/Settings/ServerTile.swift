import CarrierCore
import CarrierUI
import SwiftUI

/// The mark of a server at the left of its row, as an account's is at the left of Providers' rows, with the state's dot at its corner: the Carrier mark or the icon
/// the person gave the server, in the accent for this Mac and in purple for the server of another one. Used by the Server page and the Remote Hosts page; the row's
/// detail says the state in words.
struct ServerTile: View {
    @Environment(\.pieceTheme) private var theme
    let tone: ServerTone
    var icon: HostIcon = .carrier
    var remote = false

    var body: some View {
        let color = remote ? Color.purple : theme.accent
        mark.foregroundStyle(color)
            .frame(width: 38, height: 38).background(RoundedRectangle(cornerRadius: Tokens.Radius.tile, style: .continuous).fill(Color.primary.opacity(0.07)))
            .overlay(alignment: .bottomTrailing) { Circle().fill(tone.color).frame(width: 9, height: 9).offset(x: Tokens.Space.s3, y: Tokens.Space.s3) }
            .accessibilityHidden(true)
    }

    @ViewBuilder private var mark: some View {
        if let app = icon.appIcon {
            Glyph(app, size: 20)
        } else {
            Image(nsImage: BrandLogo.mark).renderingMode(.template).resizable().scaledToFit().frame(width: 22)
        }
    }
}
