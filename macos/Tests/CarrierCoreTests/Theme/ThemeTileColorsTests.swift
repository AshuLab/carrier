import Testing

@testable import CarrierCore

@Suite struct ThemeTileColorsTests {
    private let all = Theme.allCases.flatMap { theme in ThemeScheme.allCases.map { (theme, $0) } }

    @Test func a_tile_draws_the_surfaces_of_the_theme_and_its_sixteen_colours() {
        for (theme, scheme) in all {
            let colors = themeTileColors(theme, scheme: scheme)
            let surfaces = themeSurfaces(theme, scheme: scheme, translucent: false)
            #expect(colors.window == surfaces.window && colors.sidebar == surfaces.sidebar, "\(theme) \(scheme)")
            #expect(colors.palette.count == 16, "\(theme) \(scheme)")
            #expect(colors.palette == themeTerminalPalette(for: theme, scheme: scheme))
        }
    }

    @Test func carrier_draws_the_macs_accent_and_every_other_theme_its_own() {
        for scheme in ThemeScheme.allCases {
            #expect(themeTileColors(.carrier, scheme: scheme).accent == RGBA(hex: scheme == .dark ? Tokens.Accent.system.dark : Tokens.Accent.system.light))
            #expect(themeTileColors(.forest, scheme: scheme).accent == themeSurfaces(.forest, scheme: scheme, translucent: false).accent)
        }
    }

    @Test func the_text_of_a_tile_reads_over_what_it_is_drawn_on() {
        for (theme, scheme) in all {
            let colors = themeTileColors(theme, scheme: scheme)
            #expect(colors.ink.contrastRatio(with: colors.window) >= 4.5, "text over the window of \(theme) \(scheme)")
            #expect(colors.sidebarInk.contrastRatio(with: colors.sidebar) >= 4.5, "text over the sidebar of \(theme) \(scheme)")
            #expect(colors.selectionInk.contrastRatio(with: colors.selection) >= 4.5, "selected text of \(theme) \(scheme)")
        }
    }

    @Test func the_selection_is_the_accent_over_the_window_and_not_the_window() {
        for (theme, scheme) in all {
            let colors = themeTileColors(theme, scheme: scheme)
            #expect(colors.selection != colors.window, "\(theme) \(scheme)")
            #expect(colors.selection.alpha == 1)
        }
    }
}
