import Foundation

/// What the one surface of the main window is: the theme's window color, solid, or, while the window is translucent, that color at `blurredAlpha` over a blur of what is behind
/// the window. The sidebar, the header and the gaps between the cards all rest on it, so they are one color. The Settings window does not use it: it keeps `themeSurfaces`.
public struct WindowBackdrop: Equatable, Sendable {
    /// How much of the theme's color is kept over the blur: the rest lets the blurred desktop through.
    public static let blurredAlpha = 0.6

    /// The theme's window color, opaque (the tint included).
    public let color: RGBA
    /// Whether the desktop shows through, blurred, under `paint`.
    public let blurs: Bool

    public init(color: RGBA, blurs: Bool) {
        self.color = color
        self.blurs = blurs
    }

    /// What is laid over the blur, or the whole surface when there is none.
    public var paint: RGBA { RGBA(red: color.red, green: color.green, blue: color.blue, alpha: blurs ? Self.blurredAlpha : color.alpha) }

    /// What a view outside any window of the app (a preview) reads: Carrier's light window, solid.
    public static let standard = WindowBackdrop(color: themeSurfaces(.carrier, scheme: .light, translucent: false).window, blurs: false)
}

/// The main window's surface for a theme, a scheme and a tint. It is translucent only when Translucent windows is on, the system's Reduce Transparency is off and the window has no
/// picture: the picture wins, and Reduce Transparency draws everything solid. Carrier's own theme has no color of its own while translucent (`themeSurfaces` leaves it to the
/// system), so the surface takes its solid one.
public func windowBackdrop(_ theme: Theme, scheme: ThemeScheme, tint: Tint, translucent: Bool, reduceTransparency: Bool, hasPicture: Bool) -> WindowBackdrop {
    WindowBackdrop(
        color: themeSurfaces(theme, scheme: scheme, tint: tint, translucent: false).window,
        blurs: translucent && reduceTransparency == false && hasPicture == false)
}

/// What the sidebar rests on when Settings > Appearance > Layout > Sidebar is Solid: the theme's own sidebar color (the tint included), opaque whatever the window is.
public func solidSidebarBackdrop(_ theme: Theme, scheme: ThemeScheme, tint: Tint) -> WindowBackdrop {
    WindowBackdrop(color: themeSurfaces(theme, scheme: scheme, tint: tint, translucent: false).sidebar, blurs: false)
}
