import Foundation
import Testing

@testable import CarrierCore

@Suite struct ProjectColorTextTests {
    private static let hues: [(name: String, hue: SchemePair<UInt32>, text: SchemePair<UInt32>)] = [
        ("red", Tokens.ProjectColor.red, Tokens.ProjectColorText.red), ("orange", Tokens.ProjectColor.orange, Tokens.ProjectColorText.orange),
        ("yellow", Tokens.ProjectColor.yellow, Tokens.ProjectColorText.yellow), ("green", Tokens.ProjectColor.green, Tokens.ProjectColorText.green),
        ("teal", Tokens.ProjectColor.teal, Tokens.ProjectColorText.teal), ("blue", Tokens.ProjectColor.blue, Tokens.ProjectColorText.blue),
        ("purple", Tokens.ProjectColor.purple, Tokens.ProjectColorText.purple), ("pink", Tokens.ProjectColor.pink, Tokens.ProjectColorText.pink),
        ("mint", Tokens.ProjectColor.mint, Tokens.ProjectColorText.mint), ("cyan", Tokens.ProjectColor.cyan, Tokens.ProjectColorText.cyan),
        ("indigo", Tokens.ProjectColor.indigo, Tokens.ProjectColorText.indigo), ("brown", Tokens.ProjectColor.brown, Tokens.ProjectColorText.brown),
        ("gray", Tokens.ProjectColor.gray, Tokens.ProjectColorText.gray), ("lime", Tokens.ProjectColor.lime, Tokens.ProjectColorText.lime),
        ("fuchsia", Tokens.ProjectColor.fuchsia, Tokens.ProjectColorText.fuchsia),
    ]

    /// A group's name is read over its own tint: a header's (22 %, 30 % under the pointer) or a box's (16 %, with the header's hover on top), over the sidebar of
    /// any theme. It keeps 4.5:1 in all of them, in light and in dark, since the person can choose any.
    @Test func a_groups_name_keeps_its_contrast_over_its_tint_in_every_theme() {
        let tints = [0.22, 0.3, 0.16, 0.16 + 0.18 * (1 - 0.16)]
        for (name, hue, text) in Self.hues {
            for (theme, colors) in Tokens.themes {
                for (scheme, sidebar, hueHex, textHex) in [
                    ("light", colors.light.sidebar, hue.light, text.light), ("dark", colors.dark.sidebar, hue.dark, text.dark),
                ] {
                    for tint in tints {
                        let ground = RGBA(hex: sidebar).covered(by: RGBA(hex: hueHex, alpha: tint))
                        let ratio = RGBA(hex: textHex).contrastRatio(with: ground)
                        #expect(ratio >= 4.5, "\(name) on \(theme) (\(scheme)) at \(tint): \(ratio)")
                    }
                }
            }
        }
    }
}
