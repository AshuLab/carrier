import Foundation
import SwiftUI
import Testing
@testable import Carrier
@testable import CarrierUI

/// Settings › Terminal draws no pointer-over effect and no tooltip (docs/specs/terminal-settings-by-type.md, Native feel): the page turns them off once, for the shared pieces it
/// uses, so its own files never name `.help(` or `.onHover`, and the other Settings pages, which leave the value as it is, keep theirs.
@Suite struct TerminalSettingsPointerTests {
    /// The files of the Terminal page's screens: its tab, its groups, the rows only they use and the previews pinned over them (in Platform).
    private static let screens = [
        "TerminalTabView", "TerminalStyleGroup", "TerminalThemeGroup", "TerminalWindowGroup", "TerminalLegibilityGroup", "TerminalColorsGroup", "TerminalColorPickRow", "TerminalTypographyGroup", "TerminalFallbackFontsGroup",
        "TerminalCursorGroup", "TerminalBlocksGroup", "TerminalCommandLineGroup", "TerminalFindGroup", "TerminalPanesGroup", "TerminalInputGroup", "TerminalSafetyGroup",
        "TerminalShellGroup", "TerminalNewTerminalsGroup", "TerminalClosingGroup", "TerminalPaletteGrid", "TerminalToggleRow", "TerminalSliderRow", "TerminalLookRows",
        "TerminalStylePreview", "TerminalPreviewView",
    ]

    @Test func theScreensOwnFilesDeclareNoTooltipAndNoPointerOverState() throws {
        let folder = testPaths().sources.appendingPathComponent("Carrier")
        let files = try swiftFiles(under: folder, minimum: 20).filter { Self.screens.contains($0.deletingPathExtension().lastPathComponent) }
        #expect(files.count == Self.screens.count, "every file of the screens is found: \(files.map(\.lastPathComponent))")
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            #expect(text.contains(".help(") == false && text.contains(".onHover") == false, "\(file.lastPathComponent) draws a pointer effect or a tooltip of its own")
        }
    }

    @Test func aPageThatSaysNothingKeepsItsPointerEffects() {
        #expect(EnvironmentValues().pointerEffects, "General and the other pages keep their hover states and tooltips")
        var terminal = EnvironmentValues()
        terminal.pointerEffects = false
        #expect(terminal.pointerEffects == false)
    }

    @Test func theTerminalPageTurnsThemOffOnceAndGivesItsRowsTheirRestore() throws {
        let tab = try String(contentsOf: testPaths().sources.appendingPathComponent("Carrier/Features/Terminal/TerminalTabView.swift"), encoding: .utf8)
        #expect(tab.contains(".environment(\\.pointerEffects, false)") && tab.contains(".environment(\\.settingsRestore"))
    }
}
