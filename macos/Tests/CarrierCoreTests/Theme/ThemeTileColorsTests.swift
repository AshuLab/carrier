import Testing

@testable import CarrierCore

@Suite struct ThemeTileColorsTests {
    private let all = Theme.allCases.flatMap { theme in ThemeScheme.allCases.map { (theme, $0) } }

    @Test func carrier_draws_the_macs_accent_and_every_other_theme_its_own() {
        for scheme in ThemeScheme.allCases {
            #expect(themeTileColors(.carrier, scheme: scheme).accent == RGBA(hex: scheme == .dark ? Tokens.Accent.system.dark : Tokens.Accent.system.light))
            #expect(themeTileColors(.forest, scheme: scheme).accent == themeSurfaces(.forest, scheme: scheme, translucent: false).accent)
        }
    }
}
