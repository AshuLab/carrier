import Testing
@testable import CarrierCore

// What is painted is the color itself when solid, and at `blurredAlpha` over the blur when translucent; the color's own channels are kept.
@Test func theBlurredSurfaceIsTheThemesColorAtItsTranslucentAlpha() {
    let solid = windowBackdrop(.forest, scheme: .dark, tint: .subtle, translucent: false, reduceTransparency: false, hasPicture: false)
    let blurred = windowBackdrop(.forest, scheme: .dark, tint: .subtle, translucent: true, reduceTransparency: false, hasPicture: false)
    #expect(solid.paint == solid.color)
    #expect(blurred.paint.alpha == WindowBackdrop.blurredAlpha && blurred.paint.alpha < 1)
    #expect((blurred.paint.red, blurred.paint.green, blurred.paint.blue) == (solid.color.red, solid.color.green, solid.color.blue))
}

