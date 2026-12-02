import CarrierCore
import CarrierUI
import SwiftUI

/// What a session's row says of its background processes (a command, a monitor, a dev server): the terminal glyph and how many, in a small grey
/// capsule with no colour of its own and no motion, at the right of the second line. Nothing here says the model works: it is a fact beside the state.
/// The capsule's fill follows the row's state as the third line's does, so it does not shout on the selected row.
/// A row with room (the Sessions home) gives `names` and they take the count's place; its row combines its children, so it gives what VoiceOver
/// says as `spoken`, where the sidebar's row says the count itself and leaves the mark hidden.
struct SessionProcessMark: View {
    let count: Int
    var names: String?
    var spoken: String?
    @Environment(\.rowState) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The widest the names go before they end in an ellipsis.
    private static let namesWidth: CGFloat = 200

    private var fill: Color {
        switch state {
        case .resting: Color.primary.opacity(0.08)
        case .hovered: Color.primary.opacity(0.13)
        case .selected: Color.white.opacity(0.14)
        }
    }

    private var words: Color { state == .selected ? Color.white.opacity(0.72) : .secondary }

    var body: some View {
        HStack(spacing: Tokens.Space.s3) {
            Glyph(.terminal, size: 9)
            Text(names ?? "\(count)").scaledFont(10.5, weight: .medium).monospacedDigit().lineLimit(1).truncationMode(.tail)
        }
        .foregroundStyle(words).lineLimit(1).fixedSize(horizontal: names == nil, vertical: true).frame(maxWidth: names == nil ? nil : Self.namesWidth, alignment: .trailing)
        .padding(.horizontal, Tokens.Space.s6).frame(height: 15)
        .background(Capsule().fill(fill))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: state)
        .accessibilityHidden(spoken == nil).accessibilityLabel(spoken ?? "")
    }
}
