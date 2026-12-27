import CarrierCore
import CarrierUI
import SwiftUI

/// How the sessions list in the sidebar moves when a session changes, the order changes or one comes in or leaves (docs/ui.md, "The sessions list moves").
/// The final layout is there at once: lines only fade, nothing grows or closes in height, so every row travels to a place that does not move.
enum SessionListMotion {
    /// A spring with a small settle: 0.25 s of travel, the 15 % the settle takes beyond it.
    static let move = Animation.spring(duration: 0.2875, bounce: 0.22)
    /// How long the list counts as moving: the card stays up and the pointer lights no row.
    static let hold: TimeInterval = 0.25
    /// How long the card takes to go once its row has landed.
    static let landing: TimeInterval = 0.35

    /// A line that comes in is a fade (the list's move places it); one that leaves is a quick fade, faster than it came in (0.6 of the move).
    static let row = AnyTransition.asymmetric(insertion: .opacity, removal: .opacity.animation(.easeOut(duration: 0.15)))

    /// The title of a group: the room it takes is there at once, so its words come in a moment after the rows have found their places.
    static let header = AnyTransition.asymmetric(
        insertion: .opacity.animation(.easeOut(duration: 0.16).delay(0.10)), removal: .opacity.animation(.easeOut(duration: 0.08))
    )
}

extension EnvironmentValues {
    /// The sessions list is moving under the pointer: a row is not lit, and shows no buttons, until it has settled.
    @Entry var listMoving = false
}

/// What the sidebar rests on, opaque (the window's color or a solid sidebar's own, or a material where the window is translucent), for what has to cover the rows it crosses.
struct SidebarFill: View {
    @Environment(\.windowBackdrop) private var backdrop

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.control)
        if backdrop.blurs {
            Color.clear.glassSurface(material: .thinMaterial, flat: .clear, edge: false, in: shape)
        } else {
            shape.fill(Color(backdrop.color))
        }
    }
}

/// The card under a row that travels: opaque, a little lighter than the sidebar, with an edge and a shadow, so the row reads as passing over the others.
/// It is always in the row and only its opacity changes (on at once, off with a fade): a view inserted while the row travels is born at the row's
/// destination (SwiftUI moves each view by itself) and would stay there while the row goes by.
struct RowCard: View {
    let on: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.control)
        SidebarFill()
            .overlay(shape.fill(Color.primary.opacity(0.07)))
            .overlay(shape.strokeBorder(Color.primary.opacity(0.12)))
            .shadow(color: .black.opacity(0.4), radius: 7, y: 2)
            .opacity(on ? 1 : 0)
            .animation(on ? nil : .easeOut(duration: SessionListMotion.landing), value: on)
            .allowsHitTesting(false)
    }
}
