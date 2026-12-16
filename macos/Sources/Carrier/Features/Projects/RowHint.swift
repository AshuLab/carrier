import CarrierCore
import CarrierUI
import SwiftUI

/// What a click on the row under the pointer does, as a small solid pill at its end. It is always laid out and only shown under the
/// pointer, so the row is the same height with or without it.
struct RowHint: View {
    @Environment(\.pieceTheme) private var theme
    let text: String
    let shown: Bool

    var body: some View {
        // solid: the accent deepened until the white word reads, as the title bar's pills have it
        Badge(text, tone: .accent, style: .solid)
            .opacity(shown ? 1 : 0).accessibilityHidden(true)
    }
}
