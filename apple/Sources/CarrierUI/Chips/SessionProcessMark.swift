import CarrierCore
import SwiftUI

/// What a session's row says of its background processes (a command, a monitor, a dev server): the terminal glyph and how many, in a small grey
/// capsule with no colour of its own and no motion, at the right of the second line. Nothing here says the model works: it is a fact beside the state.
/// The capsule's fill follows the row's state as the third line's does, so it does not shout on the selected row.
/// A row with room (the Sessions home) gives `names` and they take the count's place; its row combines its children, so it gives what VoiceOver
/// says as `spoken`, where the sidebar's row says the count itself and leaves the mark hidden.
public struct SessionProcessMark: View {
    let count: Int
    var names: String?
    var spoken: String?
    @Environment(\.rowState) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The widest the names go before they end in an ellipsis.
    private static let namesWidth: CGFloat = 200

    public init(count: Int, names: String? = nil, spoken: String? = nil) {
        (self.count, self.names, self.spoken) = (count, names, spoken)
    }

    public var body: some View {
        Badge(style: .subtle, size: .small) {
            HStack(spacing: Tokens.Space.s3) {
                Glyph(.terminal, size: 9)
                Text(names ?? "\(count)").lineLimit(1).truncationMode(.tail)
            }
            .fixedSize(horizontal: names == nil, vertical: true).frame(maxWidth: names == nil ? nil : Self.namesWidth, alignment: .trailing)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: state)
        .accessibilityHidden(spoken == nil).accessibilityLabel(spoken ?? "")
    }
}
