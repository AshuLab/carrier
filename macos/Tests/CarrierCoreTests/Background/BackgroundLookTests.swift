import Foundation
import Testing
@testable import CarrierCore

private let window = RGBA(hex: 0x1b1b1d)
private let white = BackgroundLegibility(extremes: ImageExtremes(darkest: 255, lightest: 255), hasFineDetail: false)
private let dark = BackgroundLegibility(extremes: ImageExtremes(darkest: 0, lightest: 0), hasFineDetail: false)
private let detailed = BackgroundLegibility(extremes: ImageExtremes(darkest: 0, lightest: 0), hasFineDetail: true)

private func look(blur: Double = 12, veil: Double = 0.35, saturation: Double = 1, _ legibility: BackgroundLegibility?, scheme: ThemeScheme = .dark) -> BackgroundLook {
    BackgroundLook(blur: blur, veil: veil, saturation: saturation, legibility: legibility, scheme: scheme, window: window)
}

@Suite struct BackgroundLookTests {
    @Test func withNoPictureNothingIsAskedAndTheSlidersKeepTheirWholeRange() {
        let none = look(nil)
        #expect(none.minimumBlur == 0 && none.veilFloor == 0)
        #expect(none.shownBlur == 12 && none.shownVeil == 0.35)
        #expect(none.blurSlider == 0...40 && none.veilSlider == 0...0.9)
    }

    @Test func finePictureDetailRaisesTheBlurToTenButAHigherChoiceStays() {
        #expect(look(blur: 2, detailed).shownBlur == 10 && look(blur: 2, detailed).blurSlider == 10...40)
        #expect(look(blur: 25, detailed).shownBlur == 25)
        #expect(look(blur: 2, dark).shownBlur == 2)
    }

    @Test func aThemeWithNoColorOfItsOwnVeilsWithCarriersSolidOne() {
        let carrier = themeSurfaces(.carrier, scheme: .dark, translucent: false)
        let translucent = themeSurfaces(.carrier, scheme: .dark, translucent: true)
        #expect(translucent.window.alpha == 0)
        #expect(BackgroundLook.opaqueWindow(translucent, scheme: .dark) == carrier.window)
        let ocean = themeSurfaces(.ocean, scheme: .dark, translucent: false)
        #expect(BackgroundLook.opaqueWindow(ocean, scheme: .dark) == ocean.window)
    }
}
