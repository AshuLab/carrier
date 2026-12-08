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
    @Test func theThreeValuesAreKeptInsideTheirRanges() {
        let low = look(blur: -5, veil: -1, saturation: 0, nil)
        let high = look(blur: 99, veil: 3, saturation: 9, nil)
        #expect(low.blur == 0 && low.veil == 0 && low.saturation == 0.4)
        #expect(high.blur == 40 && high.veil == 0.9 && high.saturation == 1.6)
        #expect(BackgroundLook.blurRange == 0...40 && BackgroundLook.veilRange == 0...0.9 && BackgroundLook.saturationRange == 0.4...1.6)
    }

    @Test func theDefaultsOfThePreferencesAreInsideTheRanges() {
        #expect(BackgroundLook.blurRange.contains(Preference.appearanceBackgroundBlur.defaultValue))
        #expect(BackgroundLook.veilRange.contains(Preference.appearanceBackgroundVeil.defaultValue))
        #expect(BackgroundLook.saturationRange.contains(Preference.appearanceBackgroundSaturation.defaultValue))
    }

    @Test func withNoPictureNothingIsAskedAndTheSlidersKeepTheirWholeRange() {
        let none = look(nil)
        #expect(none.minimumBlur == 0 && none.veilFloor == 0)
        #expect(none.shownBlur == 12 && none.shownVeil == 0.35)
        #expect(none.blurSlider == 0...40 && none.veilSlider == 0...0.9)
    }

    @Test func aPictureThatFightsTheTextRaisesTheVeilAndTheSliderMinimumButNotThePersonsValue() {
        let bright = look(veil: 0.2, white)
        #expect(bright.veilFloor > 0.5)
        #expect(bright.veil == 0.2 && bright.shownVeil == bright.veilFloor)
        #expect(bright.veilSlider == bright.veilFloor...0.9)
        // the same choice over a picture that asks for less gets its own value back
        let kind = look(veil: 0.2, dark)
        #expect(kind.veilFloor == 0 && kind.shownVeil == 0.2)
    }

    @Test func aVeilAboveTheFloorIsTheirsAndOneBelowIsRaised() {
        let floor = look(white).veilFloor
        #expect(look(veil: 0.9, white).shownVeil == 0.9)
        #expect(look(veil: floor - 0.1, white).shownVeil == floor)
    }

    @Test func theFloorFollowsTheScheme() {
        #expect(look(white, scheme: .dark).veilFloor > 0.5)
        #expect(look(white, scheme: .light).veilFloor == 0)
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
