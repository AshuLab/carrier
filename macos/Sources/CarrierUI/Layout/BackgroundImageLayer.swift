import CarrierCore
import SwiftUI

/// The picture behind the whole window: scaled to fill, blurred by `look.shownBlur`, at `look.saturation`, and under a veil of the window's color (`look.window`)
/// as strong as `look.shownVeil`, so the panels and the text over it stay readable. It takes the picture and the look and reads nothing else (the hidden
/// picture of Reduce Transparency, and the preferences, are the window's to decide); it fills the room it is given and never sizes its parent.
public struct BackgroundImageLayer: View {
    let image: CGImage
    let look: BackgroundLook

    public init(image: CGImage, look: BackgroundLook) {
        self.image = image
        self.look = look
    }

    public var body: some View {
        Color.clear
            .overlay {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .saturation(look.saturation)
                    // opaque, so the blur does not fade the picture's edges into the window's color
                    .blur(radius: look.shownBlur, opaque: true)
            }
            .overlay(Color(look.window).opacity(look.shownVeil))
            .clipped()
            .accessibilityHidden(true)
    }
}

extension BackgroundLook {
    /// The look the person's three values give `picture` in the scheme showing now, over `surfaces`' window color.
    public init(blur: Double, veil: Double, saturation: Double, picture: BackgroundPicture?, scheme: ColorScheme, surfaces: ThemeSurfaces) {
        let themeScheme: ThemeScheme = scheme == .dark ? .dark : .light
        self.init(
            blur: blur, veil: veil, saturation: saturation, legibility: picture?.legibility, scheme: themeScheme,
            window: Self.opaqueWindow(surfaces, scheme: themeScheme))
    }
}
