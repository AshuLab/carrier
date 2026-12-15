import AppKit
import CarrierTerminal
import Foundation
import Testing
@testable import Carrier
@testable import CarrierCore

/// What the app gives the terminal package's block controls: its words, its clipboard and the corner its pane controls take. The rules of the controls
/// themselves (the actions, Run Again, Stop, the bar's place and width) are the package's, with their tests in `macos/terminal`.
@MainActor @Suite struct TerminalBlockHostTests {
    private let english = (bundle: Copy.bundle("en"), locale: Locale(identifier: "en_US"))
    private let spanish = (bundle: Copy.bundle("es"), locale: Locale(identifier: "es_AR"))

    @Test func theAppsEnglishIsThePackagesDefaultWordsSoTheyCannotDrift() {
        #expect(TerminalBlockHost.strings(bundle: english.bundle, locale: english.locale) == BlockActionStrings())
    }

    @Test func aBlockIsCopiedThroughTheAppsClipboard() {
        let board = NSPasteboard(name: NSPasteboard.Name("carrier.test.\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        let pasteboard: any BlockPasteboard = SystemClipboard(board: board)
        pasteboard.copy("pnpm test")
        #expect(board.string(forType: .string) == "pnpm test")
    }

    @Test func theBarsRestInkReadsAtThreeToOneInEveryThemeOfTheApp() {
        for theme in Theme.allCases {
            for scheme in ThemeScheme.allCases {
                let applied = TerminalAppearanceMapper.configuration(for: TerminalAppearanceProfile(theme: theme, scheme: scheme)).appearance.theme
                // the pane's own surface, the hover card's and a failed block's tint, as the package draws them
                let surfaces = [
                    applied.background, applied.background.mixed(with: applied.foreground, by: 0.05),
                    applied.background.mixed(with: applied.palette[1], by: 0.08),
                ]
                for surface in surfaces {
                    let share = applied.foreground.inkShare(on: surface)
                    let contrast = surface.mixed(with: applied.foreground, by: share).contrast(with: surface)
                    #expect(share >= 0.6 && share <= 1 && contrast >= 3, "\(theme) \(scheme): \(share) gives \(contrast)")
                }
            }
        }
    }
}
