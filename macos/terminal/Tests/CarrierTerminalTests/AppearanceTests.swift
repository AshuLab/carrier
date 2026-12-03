@testable import CarrierTerminal
import Foundation
import Testing

/// The colour settings a host maps its own onto: contrast, bold, cursor text, background opacity.
struct AppearanceTests {
    @Test func minimumContrastMovesTextOnlyAsFarAsNeeded() {
        let background = RGB(hex: 0x1E2128)
        let dim = RGB(hex: 0x30343C)
        #expect(dim.contrast(with: background) < 2)
        let fixed = dim.readable(on: background, ratio: 4.5)
        #expect(fixed.contrast(with: background) >= 4.5)
        #expect(fixed != RGB(255, 255, 255), "not all the way to white")
        #expect(RGB(hex: 0xD8DEE9).readable(on: background, ratio: 4.5) == RGB(hex: 0xD8DEE9), "readable text is left alone")
        #expect(RGB(hex: 0xEEEEEE).readable(on: RGB(hex: 0xFAFAFA), ratio: 3).luminance < RGB(hex: 0xEEEEEE).luminance,
                "on a light background it goes darker")
        #expect(RGB(255, 255, 255).contrast(with: RGB(0, 0, 0)) > 20.9)
    }

    @Test func theNewSettingsAreReadAndClamped() throws {
        let json = #"{"appearance": {"backgroundOpacity": 3, "minimumContrast": 0.2, "theme": {"bold": {"r": 255, "g": 0, "b": 0}, "cursorText": {"r": 1, "g": 2, "b": 3}}}}"#
        let configuration = try JSONDecoder().decode(TerminalConfiguration.self, from: Data(json.utf8)).validated()
        #expect(configuration.appearance.backgroundOpacity == 1)
        #expect(configuration.appearance.minimumContrast == 1)
        #expect(configuration.appearance.theme.bold == RGB(255, 0, 0))
        #expect(configuration.appearance.theme.cursorText == RGB(1, 2, 3))
        #expect(configuration.appearance.theme.foreground == TerminalTheme.dark.foreground, "the rest keeps its default")
    }

    @Test func overASeeThroughPaneTheHoverIsSeeThroughToo() {
        var configuration = TerminalConfiguration()
        #expect(HoverPaint(block: 0, configuration: configuration).fill.alpha == 1)
        configuration.appearance.backgroundOpacity = 0
        let wash = HoverPaint(block: 0, configuration: configuration).fill
        #expect(abs(wash.alpha - TerminalConfiguration.Blocks().hover.tint) < 0.001)
        #expect(wash.components?.prefix(3).map { $0 } == configuration.appearance.theme.foreground.cgColor.components?.prefix(3).map { $0 })
        configuration.blocks.hover.color = RGB(hex: 0x0A141E)
        configuration.appearance.backgroundOpacity = 0.6
        #expect(abs(HoverPaint(block: 0, configuration: configuration).fill.alpha - 0.6) < 0.001)
    }
}
