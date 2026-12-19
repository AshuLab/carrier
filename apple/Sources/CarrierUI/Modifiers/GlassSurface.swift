import CarrierCore
import SwiftUI

/// What a surface of the app is made of, by Settings > Appearance > Glass (`appearance.glass`): the system's glass or one of its materials, or flat, the window's
/// own color under a quiet fill (`flat`) and a fine edge, with no blur and no shadow. The base is solid so what scrolls under a pill, a box or a card is not seen
/// through it, as the glass blurs it. This is the one place that decides glass or flat: a pill, card, bubble, box or palette wears this and does not call
/// `glassEffect`, `.glass` or a `Material` itself (`scripts/check-structure.sh` fails when it does).
private struct GlassSurfaceModifier<S: InsettableShape>: ViewModifier {
    enum Made {
        case glass(Glass)
        case material(Material)
    }

    @AppStorage(Preference.appearanceGlass) private var glassOn
    @Environment(\.solidSurfaces) private var solid
    let made: Made
    let flat: Color
    /// The fine edge of the flat surface; off where the surface is a backdrop with no outline of its own.
    let edge: Bool
    let shape: S
    /// How much of the window's color is laid over the glass (not under it): the glass's own tint is mixed into its render and barely darkens a surface this big.
    let veil: Double

    public func body(content: Content) -> some View {
        if glassOn, solid == false {
            switch made {
            case .glass(let glass): content.background(shape.fill(Color.themeWindow.opacity(veil))).glassEffect(glass, in: shape)
            case .material(let material): content.background(material, in: shape)
            }
        } else {
            content
                // a later `background` is drawn behind the earlier one: the fill first, so the window's solid color goes behind it and the fill shows over it
                .background(shape.fill(flat))
                .background(shape.fill(Color.themeWindow))
                .overlay { if edge { shape.strokeBorder(Color.primary.opacity(0.1), lineWidth: 1) } }
        }
    }
}

extension EnvironmentValues {
    /// Whether every `glassSurface` inside is flat whatever the Glass setting says: the iPhone's feed sets it, where glass is for the controls only and a blur for each card costs frames as it scrolls.
    @Entry public var solidSurfaces = false
}

extension View {
    /// `glass` is what the surface is as glass (its tint, `interactive()`; flat is not interactive); `flat` is the fill it has over the window's color as flat.
    public func glassSurface<S: InsettableShape>(_ glass: Glass = .regular, flat: Color = Color.primary.opacity(0.07), edge: Bool = true, veil: Double = 0, in shape: S) -> some View {
        modifier(GlassSurfaceModifier(made: .glass(glass), flat: flat, edge: edge, shape: shape, veil: veil))
    }

    /// For what was a system material (a veil, a palette, a backdrop) and stays one with Glass on.
    public func glassSurface<S: InsettableShape>(material: Material, flat: Color = Color.primary.opacity(0.07), edge: Bool = true, in shape: S) -> some View {
        modifier(GlassSurfaceModifier(made: .material(material), flat: flat, edge: edge, shape: shape, veil: 0))
    }
}

/// What the glass of a panel the size of a card has over it: the window's own color at this share (`veil` of `glassSurface`), so the rim of light and the lensing stay but a
/// surface this big does not read as a bright sheet. The one number to turn to make the cards darker or lighter.
public enum CardGlass {
    public static let veil = 0.8
}
