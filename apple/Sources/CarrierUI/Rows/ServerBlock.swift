#if os(macOS) // macOS only: its tile draws `BrandLogo`, whose mark is an `NSImage`
import CarrierCore
import SwiftUI

/// The first row of Settings' sidebar: the server, with the Carrier mark on a tile of the accent a little bigger than the other rows' tiles, its name,
/// and under it a dot and one line that say where it stands ("Running · 0.26.0"). The list draws the selection behind it, as it does for every row.
/// The dot is the state's colour and the line is its word, so the colour is never alone.
public struct ServerBlock: View {
    @Environment(\.pieceTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    let title: String
    let detail: String
    let dot: Color

    public init(title: String, detail: String, dot: Color) {
        self.title = title
        self.detail = detail
        self.dot = dot
    }

    public var body: some View {
        HStack(spacing: Tokens.Space.s10) {
            // deepened on dark, as the other rows' tiles are, so the white mark keeps its contrast
            Avatar(size: .lg, fill: .color(theme.accent.mix(with: .black, by: scheme == .dark ? 0.3 : 0.05))) { _ in
                Image(nsImage: BrandLogo.mark).renderingMode(.template).resizable().scaledToFit().frame(width: 21).opacity(scheme == .dark ? 0.9 : 1)
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                Text(title).scaledFont(13.5, weight: .semibold).lineLimit(1)
                HStack(spacing: Tokens.Space.s5) {
                    Circle().fill(dot).frame(width: 6, height: 6).accessibilityHidden(true)
                    Text(detail).scaledFont(11).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
        .padding(.vertical, Tokens.Space.s2)
        .accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityValue(detail)
    }
}
#endif
