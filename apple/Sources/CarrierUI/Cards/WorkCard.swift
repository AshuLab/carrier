import CarrierCore
import SwiftUI

/// The corners of a card of the feed: 12 on the Mac, rounder on the phone (a folded card is then a capsule).
public enum WorkCard {
    #if os(iOS)
    public static let radius: CGFloat = 22
    #else
    public static let radius: CGFloat = Tokens.Radius.card
    #endif
}

/// The shell of a card in the feed: a fill and glass, rounded `WorkCard.radius` (12 on the Mac). The tool group of a session, a markdown table and the epic's
/// slices and review findings wear it, so how "a card with a line on top" looks is changed here once.
private struct WorkCardShell: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: WorkCard.radius).fill(Color.primary.opacity(0.045)))
            .glassSurface(.regular.tint(scheme == .dark ? Color.black.opacity(0.3) : nil), flat: Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: WorkCard.radius))
            // a solid base under the glass: a card that grows or folds goes over the message next to it for a moment, and the glass alone shows that text through it
            .background(RoundedRectangle(cornerRadius: WorkCard.radius).fill(Color.themeWindow))
    }
}

extension View {
    public func workCard() -> some View { modifier(WorkCardShell()) }
}
