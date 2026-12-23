import Foundation

/// What a theme's tile draws in one version of the theme: the three colours the theme paints in the app (the window, the sidebar, the accent), the
/// colours that follow from them in the terminal (the text, the selection) and the sixteen of the terminal's palette. A front-end draws the tile
/// from these and chooses none of its own.
public struct ThemeTileColors: Equatable, Sendable {
    public let window: RGBA
    public let sidebar: RGBA
    public let accent: RGBA
    /// The text over the window, and over the sidebar.
    public let ink: RGBA
    public let sidebarInk: RGBA
    /// The accent over the window as the terminal selects text, strong enough to tell at a glance, and the text over it.
    public let selection: RGBA
    public let selectionInk: RGBA
    /// The terminal's sixteen: the eight normal colours, black to white, then the eight bright ones.
    public let palette: [RGBA]
}

/// The colours of the tile of `theme` in `scheme`. Carrier's own theme has no accent, so it draws the Mac's.
public func themeTileColors(_ theme: Theme, scheme: ThemeScheme) -> ThemeTileColors {
    let surfaces = themeSurfaces(theme, scheme: scheme, translucent: false)
    let accent = surfaces.accent ?? RGBA(hex: scheme == .dark ? Tokens.Accent.system.dark : Tokens.Accent.system.light)
    let selection = surfaces.window.covered(by: RGBA(red: accent.red, green: accent.green, blue: accent.blue, alpha: 0.55))
    return ThemeTileColors(
        window: surfaces.window, sidebar: surfaces.sidebar, accent: accent,
        ink: readableInk(on: surfaces.window), sidebarInk: readableInk(on: surfaces.sidebar),
        selection: selection, selectionInk: readableInk(on: selection),
        palette: themeTerminalPalette(for: theme, scheme: scheme))
}

/// What is drawn on a fill of the accent (a glyph, a button's words): white, as the system draws it, unless the accent is so light that it falls under 3:1 (a yellow, a pastel), and then black.
public func inkOnAccent(_ accent: RGBA) -> RGBA {
    let white = RGBA(hex: 0xffffff)
    return white.contrastRatio(with: accent) >= 3 ? white : RGBA(hex: 0x000000)
}

/// White or black, whichever reads better over `background`: over any colour the better of the two is at least 4.58 to 1.
private func readableInk(on background: RGBA) -> RGBA {
    let light = RGBA(hex: 0xffffff), dark = RGBA(hex: 0x000000)
    return light.contrastRatio(with: background) >= dark.contrastRatio(with: background) ? light : dark
}
