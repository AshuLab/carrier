import Foundation
import Testing

@testable import CarrierCore

@Suite struct SoftPillTests {
    /// Panels a popover can be over: the system's material is lighter or darker with what is behind it.
    private static let grounds: [(scheme: ThemeScheme, panel: UInt32)] = [
        (.dark, 0x1c1c1e), (.dark, 0x2c2c2e), (.dark, 0x3a3a3c), (.light, 0xe8e8ed), (.light, 0xf6f6f8), (.light, 0xffffff),
    ]

    private static func hex(_ c: RGBA) -> UInt32 { UInt32((c.red * 255).rounded()) << 16 | UInt32((c.green * 255).rounded()) << 8 | UInt32((c.blue * 255).rounded()) }

    private static var colors: [UInt32] {
        var all: [UInt32] = Tokens.accents.map(\.hex)
        for (_, pair) in Tokens.themes { all += [pair.light.accent, pair.dark.accent].compactMap { $0 } }
        all += [0xffffff, 0x000000, 0xffff00, 0x808080, 0x1a1a1a, 0xfcee0a]
        for scheme in ThemeScheme.allCases { all += (0..<5).map { Self.hex(riskTint(index: $0, count: 5, scheme: scheme)) } }
        // a grid over the whole cube, for a color of the person's own
        for r in stride(from: 0, through: 255, by: 51) { for g in stride(from: 0, through: 255, by: 51) { for b in stride(from: 0, through: 255, by: 51) { all.append(UInt32(r << 16 | g << 8 | b)) } } }
        return all
    }

    /// The chosen word keeps 4.5:1 over its fill and the edge 3:1 over the panel, for any accent, in light and in dark, over any panel.
    @Test func the_word_and_the_edge_keep_their_contrast_for_any_color() {
        for color in Self.colors {
            for (scheme, panelHex) in Self.grounds {
                let panel = RGBA(hex: panelHex)
                let pill = SoftPill(tint: RGBA(hex: color), scheme: scheme, panel: panel)
                #expect(pill.ink.contrastRatio(with: pill.fill) >= 4.5, "word of \(String(color, radix: 16)) in \(scheme) over \(String(panelHex, radix: 16))")
                #expect(pill.edge.contrastRatio(with: panel) >= 3.0, "edge of \(String(color, radix: 16)) in \(scheme) over \(String(panelHex, radix: 16))")
            }
        }
    }

    /// Green for the careful end of a scale, orange in the middle, red for the free end; of only two values the freer is orange.
    @Test func the_risk_scale_goes_from_green_through_orange_to_red() {
        for scheme in ThemeScheme.allCases {
            let green = Self.hex(riskTint(index: 0, count: 3, scheme: scheme)), orange = Self.hex(riskTint(index: 1, count: 3, scheme: scheme)), red = Self.hex(riskTint(index: 2, count: 3, scheme: scheme))
            #expect(Set([green, orange, red]).count == 3)
            #expect(Self.hex(riskTint(index: 0, count: 5, scheme: scheme)) == green)
            #expect(Self.hex(riskTint(index: 4, count: 5, scheme: scheme)) == red)
            #expect(Self.hex(riskTint(index: 1, count: 2, scheme: scheme)) == orange)
        }
    }
}
