import Foundation
import Testing

@testable import CarrierCore

/// The bright step of each hue that the icon picker's circles and cells are drawn in. The popover's own surface is vibrancy over the window, so its ground is
/// taken as the lightest and the darkest it shows in each appearance.
@Suite struct ProjectColorSwatchTests {
    private static let hues: [(name: String, tile: SchemePair<UInt32>, swatch: SchemePair<UInt32>, text: SchemePair<UInt32>)] = [
        ("red", Tokens.ProjectColor.red, Tokens.ProjectColorSwatch.red, Tokens.ProjectColorText.red),
        ("orange", Tokens.ProjectColor.orange, Tokens.ProjectColorSwatch.orange, Tokens.ProjectColorText.orange),
        ("yellow", Tokens.ProjectColor.yellow, Tokens.ProjectColorSwatch.yellow, Tokens.ProjectColorText.yellow),
        ("green", Tokens.ProjectColor.green, Tokens.ProjectColorSwatch.green, Tokens.ProjectColorText.green),
        ("teal", Tokens.ProjectColor.teal, Tokens.ProjectColorSwatch.teal, Tokens.ProjectColorText.teal),
        ("blue", Tokens.ProjectColor.blue, Tokens.ProjectColorSwatch.blue, Tokens.ProjectColorText.blue),
        ("purple", Tokens.ProjectColor.purple, Tokens.ProjectColorSwatch.purple, Tokens.ProjectColorText.purple),
        ("pink", Tokens.ProjectColor.pink, Tokens.ProjectColorSwatch.pink, Tokens.ProjectColorText.pink),
        // the seven a host has besides the eight of a project (`HostColor`)
        ("mint", Tokens.ProjectColor.mint, Tokens.ProjectColorSwatch.mint, Tokens.ProjectColorText.mint),
        ("cyan", Tokens.ProjectColor.cyan, Tokens.ProjectColorSwatch.cyan, Tokens.ProjectColorText.cyan),
        ("indigo", Tokens.ProjectColor.indigo, Tokens.ProjectColorSwatch.indigo, Tokens.ProjectColorText.indigo),
        ("brown", Tokens.ProjectColor.brown, Tokens.ProjectColorSwatch.brown, Tokens.ProjectColorText.brown),
        ("gray", Tokens.ProjectColor.gray, Tokens.ProjectColorSwatch.gray, Tokens.ProjectColorText.gray),
        ("lime", Tokens.ProjectColor.lime, Tokens.ProjectColorSwatch.lime, Tokens.ProjectColorText.lime),
        ("fuchsia", Tokens.ProjectColor.fuchsia, Tokens.ProjectColorSwatch.fuchsia, Tokens.ProjectColorText.fuchsia),
    ]
    private static let lightGrounds: [UInt32] = [0xececec, 0xffffff]
    private static let darkGrounds: [UInt32] = [0x1e1e1e, 0x2a2a2a]
    private static let cell = 0.3

    private func hue(_ hex: UInt32) -> Double {
        let c = RGBA(hex: hex)
        let high = max(c.red, c.green, c.blue), low = min(c.red, c.green, c.blue), span = high - low
        guard span > 0 else { return 0 }
        let sector = switch high {
        case c.red: ((c.green - c.blue) / span).truncatingRemainder(dividingBy: 6)
        case c.green: (c.blue - c.red) / span + 2
        default: (c.red - c.green) / span + 4
        }
        return (sector < 0 ? sector + 6 : sector) / 6
    }

    /// A swatch is its tile's hue made brighter, never another colour, so the circle a person picks is the hue they get.
    @Test func a_swatch_keeps_the_hue_of_its_tile_in_both_appearances() {
        for (name, tile, swatch, _) in Self.hues {
            for hex in [swatch.light, swatch.dark] {
                let gap = abs(hue(hex) - hue(tile.light))
                #expect(min(gap, 1 - gap) < 0.04, "\(name): \(hex)")
            }
        }
    }

    /// A circle is a control and must stand out from the popover: 3:1, the bar for a graphic.
    @Test func a_swatch_stands_out_from_the_popover_in_light_and_in_dark() {
        for (name, _, swatch, _) in Self.hues {
            for ground in Self.lightGrounds {
                let ratio = RGBA(hex: swatch.light).contrastRatio(with: RGBA(hex: ground))
                #expect(ratio >= 3, "\(name) light over \(ground): \(ratio)")
            }
            for ground in Self.darkGrounds {
                let ratio = RGBA(hex: swatch.dark).contrastRatio(with: RGBA(hex: ground))
                #expect(ratio >= 3, "\(name) dark over \(ground): \(ratio)")
            }
        }
    }

    /// A mark is drawn in the hue's text step over its own cell, the swatch at 30 %; it is a graphic, so 3:1.
    @Test func a_mark_stays_readable_over_its_cell() {
        for (name, _, swatch, text) in Self.hues {
            for (hex, textHex, grounds) in [(swatch.light, text.light, Self.lightGrounds), (swatch.dark, text.dark, Self.darkGrounds)] {
                for ground in grounds {
                    let cell = RGBA(hex: ground).covered(by: RGBA(hex: hex, alpha: Self.cell))
                    let ratio = RGBA(hex: textHex).contrastRatio(with: cell)
                    #expect(ratio >= 3, "\(name) over \(ground): \(ratio)")
                }
            }
        }
    }
}
