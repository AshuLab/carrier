@testable import CarrierTerminal
import Foundation
import Testing

/// The one entry point a host configures the terminal with.
struct ConfigurationTests {
    @Test func theDefaultsAreTheDocumentedOnes() {
        let configuration = TerminalConfiguration()
        #expect(configuration.appearance.fontName == nil)
        #expect(configuration.appearance.fontSize == 14)
        #expect(configuration.appearance.ligatures)
        #expect(configuration.blocks.spacing == 8)
        #expect(configuration.blocks.showDividers)
        #expect(configuration.blocks.statusBars == StatusBars(succeeded: false, failed: true, running: true))
        #expect(configuration.style == .carrier)
        #expect(configuration.behavior.scrollbackBytes == 10_000_000)
        #expect(configuration.shell.integrationDirectory == nil)
    }

    @Test func itSurvivesARoundTrip() throws {
        var configuration = TerminalConfiguration()
        configuration.appearance.theme = .light
        configuration.appearance.fontName = "Fira Code"
        configuration.blocks.colors = BlockColors(succeeded: RGB(hex: 0x00FF00), failed: RGB(hex: 0xFF0000), running: RGB(hex: 0x0000FF))
        configuration.blocks.hover.border = true
        configuration.style = .classic
        configuration.behavior.optionAsAlt = .left
        configuration.shell.environment = ["EDITOR": "vim"]
        let data = try JSONEncoder().encode(configuration)
        #expect(try JSONDecoder().decode(TerminalConfiguration.self, from: data) == configuration)
    }

    @Test func aFileWithSomeKeysKeepsTheDefaultsForTheRest() throws {
        let json = #"{"appearance": {"fontSize": 17}, "blocks": {"hover": {"margin": 4}}, "future": {"anything": 1}}"#
        let configuration = try JSONDecoder().decode(TerminalConfiguration.self, from: Data(json.utf8))
        #expect(configuration.appearance.fontSize == 17)
        #expect(configuration.appearance.ligatures)
        #expect(configuration.blocks.hover.margin == 4)
        #expect(configuration.blocks.spacing == 8)
        #expect(configuration.style == .carrier)
    }

    @Test func numbersAreClampedToTheirRanges() {
        var configuration = TerminalConfiguration()
        configuration.appearance.fontSize = 200
        configuration.appearance.horizontalPadding = -5
        configuration.blocks.spacing = .nan
        configuration.blocks.hover.margin = 99
        configuration.behavior.scrollbackBytes = 1
        let valid = configuration.validated()
        #expect(valid.appearance.fontSize == 24)
        #expect(valid.appearance.horizontalPadding == 0)
        #expect(valid.blocks.spacing == 0)
        #expect(valid.blocks.hover.margin == 16)
        #expect(valid.behavior.scrollbackBytes == 100_000)
    }

    @Test func aShortPaletteIsCompletedInsteadOfCrashing() throws {
        let json = #"{"appearance": {"theme": {"foreground": {"r":1,"g":2,"b":3}, "background": {"r":0,"g":0,"b":0}, "selection": {"r":9,"g":9,"b":9}, "palette": [{"r":255,"g":0,"b":0}]}}}"#
        let configuration = try JSONDecoder().decode(TerminalConfiguration.self, from: Data(json.utf8)).validated()
        #expect(configuration.appearance.theme.palette.count == 16)
        #expect(configuration.appearance.theme.palette[0] == RGB(255, 0, 0))
        #expect(configuration.blockColors.failed == TerminalTheme.dark.palette[1])
    }

    @MainActor @Test func theSessionValidatesWhatItIsGiven() throws {
        var configuration = TerminalConfiguration()
        configuration.appearance.fontSize = 3
        let session = try TerminalSession(configuration: configuration)
        #expect(session.configuration.appearance.fontSize == 9)
        configuration.appearance.fontSize = 99
        session.configuration = configuration
        #expect(session.configuration.appearance.fontSize == 24)
    }
}

extension ConfigurationTests {
    @Test func anUnknownFontFallsBackToTheSystemMonospacedOne() {
        var appearance = TerminalConfiguration.Appearance()
        appearance.fontName = "No Such Font Anywhere"
        let font = appearance.resolvedFont()
        #expect(TerminalConfiguration.Appearance.cellAdvance(font) > 0)
        #expect(font.isFixedPitch)
        #expect(appearance.resolvedFont(size: 20).pointSize == 20)
    }
}

extension ConfigurationTests {
    @Test func oneUnreadableKeyNeverRejectsTheFile() throws {
        // A future cursor shape, a colour missing a channel and a number where a string belongs.
        let json = #"""
        {"appearance": {"fontSize": 17, "cursorShape": "beam", "fontName": 12,
                        "theme": {"foreground": {"r": 1, "g": 2}, "palette": "nope"}},
         "input": {"position": "top"},
         "blocks": {"colors": {"failed": {"r": 255, "g": 0, "b": 0}}}}
        """#
        let configuration = try JSONDecoder().decode(TerminalConfiguration.self, from: Data(json.utf8))
        #expect(configuration.appearance.fontSize == 17)
        #expect(configuration.appearance.cursorShape == .block)
        #expect(configuration.appearance.fontName == nil)
        #expect(configuration.appearance.theme.foreground == TerminalTheme.dark.foreground)
        #expect(configuration.appearance.theme.palette == TerminalTheme.dark.palette)
        #expect(configuration.style == .carrier)
        #expect(configuration.blocks.colors?.failed == RGB(255, 0, 0))
        #expect(configuration.blocks.colors?.succeeded == TerminalTheme.dark.palette[2])
    }

    @Test func theNewVisualSettingsAreClampedAndRead() throws {
        let json = #"{"appearance": {"cursorBlinkInterval": 9}, "blocks": {"dividerOpacity": 3, "hover": {"cornerRadius": -1}}}"#
        let configuration = try JSONDecoder().decode(TerminalConfiguration.self, from: Data(json.utf8)).validated()
        #expect(configuration.appearance.cursorBlinkInterval == 2)
        #expect(configuration.blocks.dividerOpacity == 1)
        #expect(configuration.blocks.hover.cornerRadius == 0)
    }
}

extension ConfigurationTests {
    @Test func theBarShowsByHowTheBlockEnded() {
        func span(running: Bool = false, code: Int32? = 0) -> BlockSpan {
            var block = CommandBlock(id: 0, command: "x", startedAt: Date())
            if running == false { block.finishedAt = Date(); block.exitCode = code }
            return BlockSpan(block: block, top: 0, bottom: 0, outputTop: nil)
        }
        let bars = StatusBars()
        #expect(bars.shows(span()) == false)
        #expect(bars.shows(span(code: 1)))
        #expect(bars.shows(span(running: true)))
        #expect(bars.shows(span(code: nil)) == false, "no exit code counts as succeeded")
        #expect(StatusBars(succeeded: true, failed: false, running: false).shows(span(code: 1)) == false)
    }

    @Test func barSettingsReadKeyByKey() throws {
        let json = #"{"blocks": {"statusBars": {"succeeded": true}}}"#
        let configuration = try JSONDecoder().decode(TerminalConfiguration.self, from: Data(json.utf8))
        #expect(configuration.blocks.statusBars == StatusBars(succeeded: true, failed: true, running: true))
    }
}
