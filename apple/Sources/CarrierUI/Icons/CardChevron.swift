#if os(macOS)
import CarrierCore
import SwiftUI

/// The chevron at the right of a card's line or row: right when folded, down when open. It turns in 0.12 s, or just jumps under Reduce Motion.
public struct CardChevron: View {
    let open: Bool
    var width: CGFloat = 16
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(open: Bool, width: CGFloat = 16) { self.open = open; self.width = width }

    public var body: some View {
        Glyph(.chevronRight, size: 9).foregroundStyle(.tertiary)
            .rotationEffect(.degrees(open ? 90 : 0))
            .animation(LogMetrics.chevronTurn(reduceMotion: reduceMotion).map { .easeOut(duration: $0) }, value: open)
            .frame(width: width).accessibilityHidden(true)
    }
}
#endif
