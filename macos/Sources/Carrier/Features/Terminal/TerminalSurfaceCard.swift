import CarrierCore
import CarrierUI
import SwiftUI

/// The card a terminal is drawn in, whatever the Cards setting says: a pane of the drawer and of the Terminal page, and a Settings preview. Rounded like every card
/// (`LayoutMetrics.radius`), it clips what is inside (the text, the scroller, the pane's controls) to its corners. Settings > Appearance > Glass chooses its look, from
/// the one place that decides it (`glassSurface`): with Glass on it is the system's glass as the other cards are (`CardGlass.veil` over it, its rim of light), and the pane paints
/// the terminal's own tone at the person's opacity over it, so the glass shows through as much as they chose; with Glass off it is solid, the theme's own background
/// under a hairline. Nothing blurs over the text.
struct TerminalSurfaceCard: ViewModifier {
    @AppStorage(Preference.appearanceGlass) private var glassOn
    let profile: TerminalAppearanceProfile

    /// How far the terminal is from the card's edge with Glass on: the pane's tone is painted over the glass, so at the edge it hides the glass's rim of light (sharp on one side, flat on
    /// the other); this much of the glass is left bare all round for the rim to show.
    static let rim = 2.0
    /// What the card adds at each side of what it holds.
    static func inset(glassOn: Bool) -> Double { glassOn ? rim : 0 }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: LayoutMetrics.radius, style: .continuous) }

    func body(content: Content) -> some View {
        // the pane paints its own tone over this: with Glass off the fill is opaque, so it stays solid whatever opacity the person set
        let inset = Self.inset(glassOn: glassOn)
        content
            .clipShape(RoundedRectangle(cornerRadius: LayoutMetrics.radius - inset, style: .continuous))
            .padding(inset)
            .glassSurface(flat: Color(profile.background), veil: CardGlass.veil, in: shape)
    }
}

extension View {
    func terminalSurfaceCard(_ profile: TerminalAppearanceProfile) -> some View {
        modifier(TerminalSurfaceCard(profile: profile))
    }
}
