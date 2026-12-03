import AppKit
import CarrierCore
import SwiftUI
import Testing
@testable import Carrier

/// What `color` is in an appearance, as its sRGB bytes.
@MainActor private func bytes(_ color: Color, _ name: NSAppearance.Name) -> [Int] {
    var out: [Int] = []
    NSAppearance(named: name)?.performAsCurrentDrawingAppearance {
        let rgb = NSColor(color).usingColorSpace(.sRGB)
        out = [rgb?.redComponent, rgb?.greenComponent, rgb?.blueComponent].map { Int((($0 ?? -1) * 255).rounded()) }
    }
    return out
}

private func bytes(_ hex: UInt32) -> [Int] { [Int(hex >> 16 & 0xff), Int(hex >> 8 & 0xff), Int(hex & 0xff)] }

/// Each case of `ProjectColor` draws its own hue's swatch, so a mistyped case in the switch (teal drawing blue) fails here.
@MainActor @Test func eachProjectColorDrawsItsOwnSwatchAndNotItsTilesOrTexts() {
    let swatches: [ProjectColor: SchemePair<UInt32>] = [
        .red: Tokens.ProjectColorSwatch.red, .orange: Tokens.ProjectColorSwatch.orange, .yellow: Tokens.ProjectColorSwatch.yellow,
        .green: Tokens.ProjectColorSwatch.green, .teal: Tokens.ProjectColorSwatch.teal, .blue: Tokens.ProjectColorSwatch.blue,
        .purple: Tokens.ProjectColorSwatch.purple, .pink: Tokens.ProjectColorSwatch.pink,
    ]
    #expect(swatches.count == ProjectColor.allCases.count)
    for color in ProjectColor.allCases {
        let pair = swatches[color]!
        #expect(bytes(color.swatch, .aqua) == bytes(pair.light), "\(color) light")
        #expect(bytes(color.swatch, .darkAqua) == bytes(pair.dark), "\(color) dark")
        #expect(bytes(color.swatch, .darkAqua) != bytes(color.color, .darkAqua), "\(color) is not its tile")
        #expect(bytes(color.swatch, .darkAqua) != bytes(color.textColor, .darkAqua), "\(color) is not its text")
    }
}
