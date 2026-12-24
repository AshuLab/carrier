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

@Test func whatIsDrawnOnTheAccentIsWhiteUnlessTheAccentIsTooLightForIt() {
    let white = RGBA(hex: 0xffffff), black = RGBA(hex: 0x000000)
    // the system's blue keeps the system's white; a yellow and a white accent take black
    #expect(inkOnAccent(RGBA(hex: 0x007aff)) == white && inkOnAccent(RGBA(hex: 0x1a1a1a)) == white)
    #expect(inkOnAccent(RGBA(hex: 0xf7e40b)) == black && inkOnAccent(white) == black)
}
