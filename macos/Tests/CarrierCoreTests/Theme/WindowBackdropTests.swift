import Testing
@testable import CarrierCore

// The main window's surface is the theme's own solid color, in every theme, translucent or not; Carrier's own theme has none while translucent (`themeSurfaces` leaves it to the
// system), so it keeps its solid one here.
@Test(arguments: Theme.allCases)
func theWindowsSurfaceIsTheThemesSolidColorWhetherOrNotTheWindowIsTranslucent(theme: Theme) {
    for scheme in ThemeScheme.allCases {
        let solid = themeSurfaces(theme, scheme: scheme, translucent: false).window
        for translucent in [false, true] {
            let backdrop = windowBackdrop(theme, scheme: scheme, tint: .off, translucent: translucent, reduceTransparency: false, hasPicture: false)
            #expect(backdrop.color == solid && backdrop.color.alpha == 1)
        }
    }
}

// The desktop shows through only with Translucent windows on, Reduce Transparency off and no picture: the picture wins, and Reduce Transparency draws everything solid.
@Test(arguments: [
    (true, false, false, true), (false, false, false, false), (true, true, false, false), (true, false, true, false), (true, true, true, false),
])
func theDesktopShowsThroughOnlyWhenTranslucentWithNoPictureAndNoReduceTransparency(translucent: Bool, reduce: Bool, picture: Bool, blurs: Bool) {
    #expect(windowBackdrop(.carrier, scheme: .dark, tint: .off, translucent: translucent, reduceTransparency: reduce, hasPicture: picture).blurs == blurs)
}

// What is painted is the color itself when solid, and at `blurredAlpha` over the blur when translucent; the color's own channels are kept.
@Test func theBlurredSurfaceIsTheThemesColorAtItsTranslucentAlpha() {
    let solid = windowBackdrop(.forest, scheme: .dark, tint: .subtle, translucent: false, reduceTransparency: false, hasPicture: false)
    let blurred = windowBackdrop(.forest, scheme: .dark, tint: .subtle, translucent: true, reduceTransparency: false, hasPicture: false)
    #expect(solid.paint == solid.color)
    #expect(blurred.paint.alpha == WindowBackdrop.blurredAlpha && blurred.paint.alpha < 1)
    #expect((blurred.paint.red, blurred.paint.green, blurred.paint.blue) == (solid.color.red, solid.color.green, solid.color.blue))
}

// The tint is in the surface also with Carrier's own theme while translucent, where `themeSurfaces` has only the tint's layer.
@Test func theTintReachesTheSurfaceOfCarriersThemeWhileTranslucent() {
    let plain = windowBackdrop(.carrier, scheme: .light, tint: .off, translucent: true, reduceTransparency: false, hasPicture: false)
    let tinted = windowBackdrop(.carrier, scheme: .light, tint: .strong, translucent: true, reduceTransparency: false, hasPicture: false)
    #expect(plain.color != tinted.color)
}
