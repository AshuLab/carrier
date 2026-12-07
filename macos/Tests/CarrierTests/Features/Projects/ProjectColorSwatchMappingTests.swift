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

/// The 15 colors of a host (`HostColor`) each draw their own three steps in light and in dark, and the eight names of a project draw as it does.
@MainActor @Test func eachHostColorDrawsItsOwnTintSwatchAndTextInLightAndDark() {
    let steps: [HostColor: (tint: SchemePair<UInt32>, swatch: SchemePair<UInt32>, text: SchemePair<UInt32>)] = [
        .red: (Tokens.ProjectColor.red, Tokens.ProjectColorSwatch.red, Tokens.ProjectColorText.red),
        .orange: (Tokens.ProjectColor.orange, Tokens.ProjectColorSwatch.orange, Tokens.ProjectColorText.orange),
        .yellow: (Tokens.ProjectColor.yellow, Tokens.ProjectColorSwatch.yellow, Tokens.ProjectColorText.yellow),
        .lime: (Tokens.ProjectColor.lime, Tokens.ProjectColorSwatch.lime, Tokens.ProjectColorText.lime),
        .green: (Tokens.ProjectColor.green, Tokens.ProjectColorSwatch.green, Tokens.ProjectColorText.green),
        .teal: (Tokens.ProjectColor.teal, Tokens.ProjectColorSwatch.teal, Tokens.ProjectColorText.teal),
        .blue: (Tokens.ProjectColor.blue, Tokens.ProjectColorSwatch.blue, Tokens.ProjectColorText.blue),
        .purple: (Tokens.ProjectColor.purple, Tokens.ProjectColorSwatch.purple, Tokens.ProjectColorText.purple),
        .fuchsia: (Tokens.ProjectColor.fuchsia, Tokens.ProjectColorSwatch.fuchsia, Tokens.ProjectColorText.fuchsia),
        .pink: (Tokens.ProjectColor.pink, Tokens.ProjectColorSwatch.pink, Tokens.ProjectColorText.pink),
        .mint: (Tokens.ProjectColor.mint, Tokens.ProjectColorSwatch.mint, Tokens.ProjectColorText.mint),
        .cyan: (Tokens.ProjectColor.cyan, Tokens.ProjectColorSwatch.cyan, Tokens.ProjectColorText.cyan),
        .indigo: (Tokens.ProjectColor.indigo, Tokens.ProjectColorSwatch.indigo, Tokens.ProjectColorText.indigo),
        .brown: (Tokens.ProjectColor.brown, Tokens.ProjectColorSwatch.brown, Tokens.ProjectColorText.brown),
        .gray: (Tokens.ProjectColor.gray, Tokens.ProjectColorSwatch.gray, Tokens.ProjectColorText.gray),
    ]
    #expect(HostColor.allCases.count == 15 && steps.count == 15)
    for color in HostColor.allCases {
        let pair = steps[color]!
        for (name, scheme, pick) in [("light", NSAppearance.Name.aqua, \SchemePair<UInt32>.light), ("dark", .darkAqua, \SchemePair<UInt32>.dark)] {
            #expect(bytes(color.swatch, scheme) == bytes(pair.swatch[keyPath: pick]), "\(color) swatch \(name)")
            #expect(bytes(color.tint, scheme) == bytes(pair.tint[keyPath: pick]), "\(color) tint \(name)")
            #expect(bytes(color.textColor, scheme) == bytes(pair.text[keyPath: pick]), "\(color) text \(name)")
        }
        #expect(bytes(color.swatch, .darkAqua) != bytes(color.textColor, .darkAqua), "\(color) swatch is not its text")
    }
    // the eight of a project: the same name draws the same
    for project in ProjectColor.allCases {
        let host = HostColor(rawValue: project.rawValue)!
        #expect(bytes(host.swatch, .aqua) == bytes(project.swatch, .aqua) && bytes(host.tint, .darkAqua) == bytes(project.color, .darkAqua) && bytes(host.textColor, .aqua) == bytes(project.textColor, .aqua), "\(project)")
    }
}
