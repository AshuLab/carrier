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

    @Test func theWordsFollowTheAppsLanguage() {
        let words = TerminalBlockHost.strings(bundle: spanish.bundle, locale: spanish.locale)
        #expect(words.copyCommand == "Copiar comando" && words.copyOutput == "Copiar salida" && words.selectOutput == "Seleccionar salida")
        #expect(words.runAgain == "Ejecutar de nuevo" && words.more == "Más" && words.foldPinnedCommand == "Plegar el comando fijado")
        #expect(words.stop == "Detener" && words.stopHelp == "Envía Ctrl+C para detener el comando")
    }

    @Test func aBlockIsCopiedThroughTheAppsClipboard() {
        let board = NSPasteboard(name: NSPasteboard.Name("carrier.test.\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        let pasteboard: any BlockPasteboard = SystemClipboard(board: board)
        pasteboard.copy("pnpm test")
        #expect(board.string(forType: .string) == "pnpm test")
    }

    @Test func theReservedCornerIsTheControlsPlusMarginsUnderTheToolbarInset() {
        let size = CGSize(width: 120, height: 28)
        // a lone pane or a zoomed one in the workspace: no toolbar inset beyond the margin
        #expect(TerminalBlockHost.reservedCorner(controlsSize: size, topInset: 0, margin: 8) == BlockReservedCorner(width: 136, yRange: 8...36))
        // under the toolbar
        #expect(TerminalBlockHost.reservedCorner(controlsSize: size, topInset: 52, margin: 8) == BlockReservedCorner(width: 136, yRange: 60...88))
        // a split pane's controls are wider (the zoom and equalize buttons)
        #expect(TerminalBlockHost.reservedCorner(controlsSize: CGSize(width: 180, height: 28), topInset: 0, margin: 8)?.width == 196)
    }

    @Test func stopFollowsThePersonsTextSize() {
        #expect(TerminalBlockHost.stopFontSize(scale: TypeScale(percent: 100)) == 12)
        #expect(TerminalBlockHost.stopFontSize(scale: TypeScale(percent: 130)) == 15.5)
        #expect(TerminalBlockHost.stopFontSize(scale: TypeScale(percent: 90)) == 11)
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

    @Test func thereIsNoReservedCornerUntilTheControlsAreMeasured() {
        #expect(TerminalBlockHost.reservedCorner(controlsSize: .zero, topInset: 52, margin: 8) == nil)
        #expect(TerminalBlockHost.reservedCorner(controlsSize: CGSize(width: 0, height: 28), topInset: 0, margin: 8) == nil)
    }
}
