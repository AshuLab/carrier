import CarrierTerminal
import Foundation
import Testing
@testable import Carrier
@testable import CarrierCore

/// Settings › Terminal › Colors against the terminal package: a colour that follows the theme reaches a pane as the theme's own, and a picked one replaces
/// that colour of the theme in use and no other, whichever theme that is.
@Suite struct TerminalColorsMappingTests {
    /// Each colour of `TerminalTheme`: its preference's row, its path in `TerminalConfiguration` and how to read it. The completeness test counts these as mapped.
    typealias Colour = (row: TerminalColorRow, path: String, read: (TerminalTheme) -> RGB?)

    static let colours: [Colour] = [
        (TerminalColorsSettings.rows[0], "appearance.theme.foreground", { $0.foreground }),
        (TerminalColorsSettings.rows[1], "appearance.theme.background", { $0.background }),
        (TerminalColorsSettings.rows[2], "appearance.theme.cursor", { $0.cursor }),
        (TerminalColorsSettings.rows[3], "appearance.theme.cursorText", { $0.cursorText }),
        (TerminalColorsSettings.rows[4], "appearance.theme.bold", { $0.bold }),
        (TerminalColorsSettings.rows[5], "appearance.theme.selection", { $0.selection }),
        (TerminalColorsSettings.rows[6], "appearance.theme.selectionText", { $0.selectionText }),
        (TerminalColorsSettings.rows[7], "appearance.theme.searchMatch", { $0.searchMatch }),
        (TerminalColorsSettings.rows[8], "appearance.theme.searchCurrent", { $0.searchCurrent }),
    ] + TerminalColorsSettings.paletteRows.enumerated().map { index, row in
        (row, "appearance.theme.palette.\(index)", { $0.palette[index] } as (TerminalTheme) -> RGB?)
    }

    private static let picked = RGBA(hex: 0x123456)

    private func theme(
        app: Theme = .carrier, override: Theme? = nil, scheme: ThemeScheme = .dark, _ edit: (inout TerminalColorsSettings) -> Void = { _ in }
    ) -> TerminalTheme {
        var colors = TerminalColorsSettings()
        edit(&colors)
        let profile = TerminalAppearanceProfile(theme: app, scheme: scheme, terminalSettings: TerminalSettings(themeOverride: override, colors: colors))
        return TerminalAppearanceMapper.configuration(for: profile).appearance.theme
    }

    @Test func noColourPickedIsTheThemeAsItIs() {
        #expect(theme(app: .ocean) == theme(app: .ocean) { $0 = TerminalColorsSettings() })
        #expect(TerminalColorsSettings().palette.count == 16 && TerminalColorsSettings().palette.allSatisfy { $0 == nil })
    }

    /// The same for every colour the package's theme holds: a row is not a decoration, it reaches its own setting.
    @Test func everyColourOfTheThemeIsReachedByItsPreferenceAndOnlyByIt() throws {
        #expect(Self.colours.count == 25 && Set(Self.colours.map(\.path)).count == 25)
        let own = theme(app: .carrier)
        for colour in Self.colours {
            let suite = "carrier.terminal.colors.\(UUID().uuidString)"
            let defaults = try #require(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            defaults.set(Self.picked.hexString, forKey: colour.row.key.name)
            let preferences = AppPreferences(defaults: defaults)
            let profile = TerminalAppearanceMapper.makeProfile(theme: .carrier, scheme: .dark, preferences: preferences, translucent: false)
            let applied = TerminalAppearanceMapper.configuration(for: profile).appearance.theme
            #expect(colour.read(applied) == RGB(Self.picked), "\(colour.row.key.name) did not reach \(colour.path)")
            for other in Self.colours where other.path != colour.path {
                #expect(other.read(applied) == other.read(own), "\(colour.row.key.name) changed \(other.path)")
            }
        }
    }

    @Test func aStoredValueThatIsNotAColourFollowsTheTheme() throws {
        let suite = "carrier.terminal.colors.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("not a colour", forKey: Preference.terminalColorsForeground.name)
        defaults.set("#12345", forKey: Preference.terminalColorsPalette3.name)
        defaults.set("#ABCDEF", forKey: Preference.terminalColorsBold.name)
        let colors = AppPreferences(defaults: defaults).terminal.colors
        #expect(colors.foreground == nil && colors.palette[3] == nil)
        #expect(colors.bold == RGBA(hexString: "#abcdef"))
    }

    @Test func aHexStringIsSevenCharactersOfHexDigitsAndNothingElse() {
        #expect(RGBA(hexString: "#abcdef") == RGBA(hexString: "#ABCDEF"))
        #expect(RGBA(hexString: "#123456") != nil)
        for malformed in ["#+12345", "#-12345", "#12 456", "#12345", "#1234567", "123456", "#12345g", "#１２３４５６", ""] {
            #expect(RGBA(hexString: malformed) == nil, "\(malformed)")
        }
    }

    @Test func pickingAndReturningToTheThemeStoresAndThenRemovesTheKey() throws {
        let suite = "carrier.terminal.colors.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(defaults: defaults)
        var terminal = preferences.terminal
        terminal.colors.palette[15] = Self.picked
        terminal.colors.searchCurrent = Self.picked
        preferences.terminal = terminal
        #expect(defaults.string(forKey: Preference.terminalColorsPalette15.name) == "#123456")
        #expect(defaults.string(forKey: Preference.terminalColorsSearchCurrent.name) == "#123456")
        #expect(preferences.terminal.colors.palette[15] == Self.picked)
        terminal.colors = TerminalColorsSettings()
        preferences.terminal = terminal
        #expect(defaults.object(forKey: Preference.terminalColorsPalette15.name) == nil && defaults.object(forKey: Preference.terminalColorsSearchCurrent.name) == nil)
    }
}
