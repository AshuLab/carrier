import CarrierCore
import SwiftUI

/// What a panel of the window rests on, by Settings > Appearance > Layout and Glass: with Cards on, a rounded card (`layout.radius`) that is the system's glass
/// with Glass on (its rim of light, with the window's color laid over it at `CardGlass.veil` so a surface this big stays calm) and with Glass off a thin lift of the window's own
/// color, and with Border on a hairline; with Cards off, nothing is drawn and the content rests on the window's background. The content is clipped to the same corners
/// either way, so nothing of it, a list's full-width rows, shows outside the panel and the content does not jump when the card goes.
private struct PanelCardModifier: ViewModifier {
    private static let lift = 0.045
    private static let edge = 0.1

    let layout: LayoutMetrics
    let clipsWithoutCards: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: layout.radius, style: .continuous)
        if layout.cards {
            content
                .clipShape(shape)
                .glassSurface(flat: Color.primary.opacity(Self.lift), edge: false, veil: CardGlass.veil, in: shape)
                .overlay { if layout.bordered { shape.strokeBorder(Color.primary.opacity(Self.edge), lineWidth: 1) } }
        } else if clipsWithoutCards {
            content.clipShape(shape)
        } else {
            content
        }
    }
}

extension View {
    /// The panel's card as the layout in `layout` says. Apply it to every panel of the window's detail (the page with its header, the terminal drawer, the
    /// epic's inspector) so they all take their look from one place.
    /// `clipsWithoutCards` off leaves the content square when there are no cards: for a panel whose own content has an edge to show (the terminal), which the
    /// window's corners clip where they meet them.
    public func panelCard(_ layout: LayoutMetrics, clipsWithoutCards: Bool = true) -> some View {
        modifier(PanelCardModifier(layout: layout, clipsWithoutCards: clipsWithoutCards))
    }
}
