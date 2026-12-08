import CoreGraphics
import Foundation
import Testing
@testable import CarrierCore

/// A `side` x `side` image drawn by `shade`, which gives the gray from 0 to 1 at a column and a row.
private func image(side: Int = 96, _ shade: (Int, Int) -> Double) throws -> CGImage {
    let context = try #require(CGContext(
        data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    for row in 0..<side {
        for column in 0..<side {
            let gray = shade(column, row)
            context.setFillColor(red: gray, green: gray, blue: gray, alpha: 1)
            context.fill(CGRect(x: column, y: row, width: 1, height: 1))
        }
    }
    return try #require(context.makeImage())
}

private func flat(_ gray: Double) throws -> CGImage { try image { _, _ in gray } }

private let lightWindow = RGBA(hex: 0xe9e7ea), lightText = RGBA(hex: 0x1d1d1f)
private let darkWindow = RGBA(hex: 0x1b1b1d), darkText = RGBA(hex: 0xf2f2f4)

@Suite struct BackgroundLegibilityTests {
    @Test func theExtremesAreTheFifthAndNinetyFifthPercentileOfTheGray() throws {
        // a left half of 20 and a right half of 220: both percentiles fall inside a half
        let halves = try #require(BackgroundLegibility(measuring: image(side: 240) { column, _ in column < 120 ? 20.0 / 255 : 220.0 / 255 }))
        #expect(abs(halves.extremes.darkest - 20) < 2 && abs(halves.extremes.lightest - 220) < 2)
        let mid = try #require(BackgroundLegibility(measuring: flat(128.0 / 255)))
        #expect(abs(mid.extremes.darkest - 128) < 1 && abs(mid.extremes.lightest - 128) < 1)
    }

    @Test func aCheckerboardHasFineDetailAndAFlatOrSmoothImageDoesNot() throws {
        let checkerboard = try image(side: 384) { column, row in (column / 4 + row / 4) % 2 == 0 ? 0 : 1 }
        #expect(try #require(BackgroundLegibility(measuring: checkerboard)).hasFineDetail)
        #expect(try #require(BackgroundLegibility(measuring: flat(0.5))).hasFineDetail == false)
        let gradient = try image { column, _ in Double(column) / 95 }
        #expect(try #require(BackgroundLegibility(measuring: gradient)).hasFineDetail == false)
    }

    @Test func fineDetailAsksForTenPointsOfBlurAtLeast() {
        #expect(BackgroundLegibility(extremes: ImageExtremes(darkest: 0, lightest: 255), hasFineDetail: true).minimumBlur == 10)
        #expect(BackgroundLegibility(extremes: ImageExtremes(darkest: 0, lightest: 255), hasFineDetail: false).minimumBlur == 0)
    }

    @Test func aMidGrayNeedsLittleVeilAndTheWorstImageNeedsAlmostTheMost() {
        func floor(_ gray: Double, _ scheme: ThemeScheme) -> Double {
            let (window, text) = scheme == .dark ? (darkWindow, darkText) : (lightWindow, lightText)
            return BackgroundLegibility(extremes: ImageExtremes(darkest: gray, lightest: gray), hasFineDetail: false).veilFloor(scheme: scheme, window: window, text: text)
        }
        #expect(floor(128, .dark) < 0.3 && floor(128, .light) < 0.3)
        // a dark scheme over white and a light scheme over black: the cap is 0.9, and the floor reaches the 4.5 before it
        #expect(floor(255, .dark) > 0.5 && floor(255, .dark) <= 0.9)
        #expect(floor(0, .light) > 0.5 && floor(0, .light) <= 0.9)
        // what suits the scheme needs none
        #expect(floor(0, .dark) == 0 && floor(255, .light) == 0)
    }

    @Test func theFloorGrowsAsTheImageGetsWorse() {
        func floor(_ extremes: ImageExtremes, _ scheme: ThemeScheme) -> Double {
            let (window, text) = scheme == .dark ? (darkWindow, darkText) : (lightWindow, lightText)
            return BackgroundLegibility(extremes: extremes, hasFineDetail: false).veilFloor(scheme: scheme, window: window, text: text)
        }
        let dark = stride(from: 0.0, through: 255, by: 15).map { floor(ImageExtremes(darkest: 0, lightest: $0), .dark) }
        let light = stride(from: 255.0, through: 0, by: -15).map { floor(ImageExtremes(darkest: $0, lightest: 255), .light) }
        #expect(dark == dark.sorted() && light == light.sorted())
        #expect(dark.first == 0 && dark.last! > 0 && light.first == 0 && light.last! > 0)
    }

    @Test func theVeilFloorReallyReachesTheContrastAndTheStepBeforeDoesNot() {
        let legibility = BackgroundLegibility(extremes: ImageExtremes(darkest: 0, lightest: 230), hasFineDetail: false)
        let floor = legibility.veilFloor(scheme: .dark, window: darkWindow, text: darkText)
        func contrast(_ veil: Double) -> Double {
            darkText.contrastRatio(with: RGBA(red: 230.0 / 255, green: 230.0 / 255, blue: 230.0 / 255).blended(toward: darkWindow, fraction: veil))
        }
        #expect(floor > 0 && contrast(floor) >= 4.5 && contrast(floor - 0.01) < 4.5)
    }

    @Test func aTextThatCannotReachTheContrastGetsTheCap() {
        let legibility = BackgroundLegibility(extremes: ImageExtremes(darkest: 0, lightest: 255), hasFineDetail: false)
        #expect(legibility.veilFloor(scheme: .dark, window: RGBA(hex: 0x808080), text: RGBA(hex: 0x909090)) == 0.9)
    }
}
