import Foundation
import Testing

@testable import CarrierCore

@Suite struct BadgeToneTests {
    /// Panels a badge can be over: the cards of Settings, a popover, the window, in light and in dark.
    private static let grounds: [(scheme: ThemeScheme, panel: UInt32)] = [
        (.dark, 0x1c1c1e), (.dark, 0x2c2c2e), (.dark, 0x3a3a3c), (.light, 0xe8e8ed), (.light, 0xf6f6f8), (.light, 0xffffff),
    ]

    /// The accents a theme or the person can choose.
    private static var accents: [UInt32] {
        var all: [UInt32] = Tokens.accents.map(\.hex)
        for (_, pair) in Tokens.themes { all += [pair.light.accent, pair.dark.accent].compactMap { $0 } }
        return all + [0xffffff, 0x000000, 0xffff00, 0x808080]
    }

    /// Every tone keeps its word at 4.5:1 over its fill and over the bare panel (the outline), and its edge at 3:1 over the panel, in light and in dark.
    @Test func every_tone_is_legible_over_any_panel() {
        let tones = BadgeTone.named + Self.accents.map { BadgeTone.color(RGBA(hex: $0)) }
        for tone in tones {
            for (scheme, panelHex) in Self.grounds {
                let panel = RGBA(hex: panelHex)
                let look = tone.look(scheme, accent: RGBA(hex: 0x0a84ff), panel: panel)
                #expect(look.ink.contrastRatio(with: look.fill) >= 4.5, "\(tone) word over its fill, \(scheme) over \(String(panelHex, radix: 16))")
                #expect(look.ink.contrastRatio(with: panel) >= 4.5, "\(tone) word over the panel, \(scheme) over \(String(panelHex, radix: 16))")
                #expect(look.edge.contrastRatio(with: panel) >= 3.0, "\(tone) edge, \(scheme) over \(String(panelHex, radix: 16))")
            }
        }
    }

    /// The accent tone is the accent it is given, whatever it is.
    @Test func the_accent_tone_takes_the_accent_it_is_given() {
        for scheme in ThemeScheme.allCases {
            let accent = RGBA(hex: 0xff2d55)
            #expect(BadgeTone.accent.tint(scheme, accent: accent) == accent)
        }
    }

    /// Two tones never share a tint, or a state would be told from another by its word alone.
    @Test func the_named_tones_are_told_apart() {
        for scheme in ThemeScheme.allCases {
            let tints = BadgeTone.named.map { $0.tint(scheme, accent: RGBA(hex: 0xff2d55)) }
            for (index, tint) in tints.enumerated() { #expect(tints.firstIndex(of: tint) == index, "\(BadgeTone.named[index]) in \(scheme)") }
        }
    }

    /// The white word of a solid badge keeps 4.5:1 over its fill, for every tone and any accent.
    @Test func the_white_word_of_a_solid_badge_reads_over_its_fill() {
        let tones = BadgeTone.named + Self.accents.map { BadgeTone.color(RGBA(hex: $0)) }
        for tone in tones {
            for scheme in ThemeScheme.allCases {
                let fill = tone.solidFill(scheme, accent: RGBA(hex: 0x0a84ff))
                #expect(RGBA(hex: 0xffffff).contrastRatio(with: fill) >= 4.5, "\(tone) in \(scheme)")
            }
        }
    }
}
