import CarrierCore
import CarrierUI
import SwiftUI

/// Settings page for the embedded terminal (docs/specs/terminal-settings-by-type.md): a home of nine cards in three families, and a screen for each (`TerminalScreen`), each
/// a place of the window's history (‹ ›) as Dictation's are. A screen is its subsections, in `TerminalSettingsTable`'s order, with the preview of the screens that have one as one more block among them
/// (`TerminalScenePreview`; where it goes is each screen's, in `screenView`); each group is its own file, so the
/// groups a later change adds do not grow this one. Blocks and Command line say why they are hidden while the style is Classic or Shell integration is off, with the button that
/// fixes it (`terminalHiddenCauses`); the find bar's subsection stays, with a preview that draws only its Search mode. The page's Reset is the toolbar's, on the home and on every screen. The page draws no pointer-over effect and
/// no tooltip (`\.pointerEffects`), gives every row its ↺ (`\.settingsRestore`, `TerminalRestore`) and each screen the same "Restore section" footer.
struct TerminalTabView: View {
    /// Where the page is: nothing for the home, or the path of one of its screens.
    var place = SettingsPlace(.terminal)
    var go: (SettingsPlace) -> Void = { _ in }
    // read so the page redraws when the style or Shell integration changes, whoever changes it (the notices' buttons set them)
    @AppStorage(Preference.terminalStyle) private var style
    @AppStorage(Preference.terminalShellIntegration) private var integration
    /// Counted again whenever a preference changes, so the Restore section button follows the values.
    @State private var changed = 0
    /// Which subsections have their "Fine tuning" open: closed until opened, and opened for the row a search chose when that row is fine.
    @State private var fine = FineTuningState()
    /// The row the person last changed or focused on this screen, which decides the state the screen's preview is drawn in (`TerminalScenePreview`): the cursor without the window's focus for the outline's
    /// row, the pointer over a block for the hover's, the bar's and the actions', and the Command line mode of the row. A preview has no control, so it always shows what that row edits; none is the plain state.
    @State private var touchedRow: String?
    @Environment(\.settingsTargetRow) private var targetRow

    private var screen: TerminalScreen? { place.path.first.flatMap(TerminalScreen.init(rawValue:)) }
    private var hidden: [TerminalHiddenCause] { terminalHiddenCauses(style: style, integration: integration) }
    private let reset = { AppPreferences().reset(.terminal) }

    /// What a row's ↺ asks: is the row modified, and give it its default back. A constant, so the rows do not redraw when the page does.
    private static let rowRestore = SettingsRowRestore(
        isModified: { id in TerminalRestore.row(id: id).map { TerminalRestore.isModified($0) } ?? false },
        restore: { id in TerminalRestore.row(id: id).map { TerminalRestore.restore([$0]) } }
    )

    var body: some View {
        // the id makes each screen its own body: the Reset it offers is taken in when it appears and given back when it goes
        Group {
            if let screen { screenView(screen) } else { home }
        }
        .id(screen)
        .onChange(of: screen) { touchedRow = nil }
        .environment(\.pointerEffects, false)
        .environment(\.settingsRestore, Self.rowRestore)
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in changed += 1 }
        .onChange(of: targetRow, initial: true) { if let targetRow { fine.reveal(rowID: targetRow) } }
    }

    /// Whether a subsection's Fine tuning is open: by hand, or because the row a search is taking the person to is in it (at once, so the page can scroll to it).
    private func fineBinding(_ subsection: TerminalSubsection) -> Binding<Bool> {
        var chosen = FineTuningState()
        if let targetRow { chosen.reveal(rowID: targetRow) }
        return Binding(get: { fine.isOpen(subsection) || chosen.isOpen(subsection) }, set: { fine.set(subsection, open: $0) })
    }

    // MARK: the home

    private var home: some View {
        SettingsPageBody(reset: reset) {
            ForEach(TerminalFamily.allCases, id: \.self) { family in
                SettingsGroup(id: family.rawValue, title: family.title(), card: false) {
                    VStack(spacing: Tokens.Space.s12) {
                        ForEach(family.screens, id: \.self) { card($0) }
                    }
                    // a form's section header, where the cards sit, draws what it holds in the secondary style, which dimmed the titles of every family but the first
                    .foregroundStyle(.primary)
                }
            }
        }
    }

    private func card(_ screen: TerminalScreen) -> some View {
        SectionCard(
            title: screen.title(), detail: screen.detail(), icon: screen.icon, tint: screen.tint,
            action: { go(SettingsPlace(.terminal, path: screen.path)) },
            status: { if terminalScreenIsHidden(screen, hidden: hidden) { notice(screen, compact: true) } }
        )
    }

    /// Why the screen is hidden, and the button of each cause; Command line also says ⌘F stays, because its find bar does.
    private func notice(_ screen: TerminalScreen, compact: Bool = false) -> some View {
        SectionNotice(
            icon: .lock,
            text: (hidden.map { $0.notice() } + (screen == .commandLine ? [Copy.terminalFindStaysAvailable()] : [])).joined(separator: " · "),
            buttons: hidden.map { cause in SectionNotice.Button(cause.button()) { cause.fix() } }, compact: compact)
    }

    // MARK: the screens

    private func screenView(_ screen: TerminalScreen) -> some View {
        let visible = TerminalRestore.visibleRows(of: screen, hidden: hidden)
        return SectionScreen(
            title: screen.title(), detail: screen.detail(), reset: reset,
            restore: (TerminalRestore.anyModified(visible), { TerminalRestore.restore(visible) })
        ) {
            if terminalScreenIsHidden(screen, hidden: hidden) { SettingsGroup(title: "") { notice(screen) } }
            switch screen {
            case .styleAndTheme:
                TerminalThemeGroup()
                TerminalStyleGroup()
                TerminalScenePreview(screen: .styleAndTheme)
                TerminalWindowGroup()
                TerminalLegibilityGroup()
            case .colors:
                TerminalColorsGroup(searchFineOpen: fineBinding(.search))
                TerminalScenePreview(screen: .colors)
            case .text:
                TerminalTypographyGroup(stylesFineOpen: fineBinding(.lineHeightAndStyles)) { TerminalScenePreview(screen: .text) }
                TerminalFallbackFontsGroup()
            case .cursor:
                TerminalCursorGroup(shapeFineOpen: fineBinding(.cursorShape), touched: { touchedRow = $0 })
                TerminalScenePreview(screen: .cursor, touchedRow: touchedRow)
            case .blocks:
                // hidden, Blocks shows only its notice: no preview
                if terminalScreenIsHidden(.blocks, hidden: hidden) == false {
                    TerminalBlocksGroup(fine: fineBinding, touched: { touchedRow = $0 })
                    TerminalScenePreview(screen: .blocks, touchedRow: touchedRow)
                }
            case .commandLine:
                if terminalScreenIsHidden(.commandLine, hidden: hidden) == false { TerminalCommandLineGroup(fine: fineBinding, touched: { touchedRow = $0 }) }
                if terminalSubsectionIsVisible(.find, hidden: hidden) {
                    TerminalFindGroup(fineOpen: fineBinding(.find), openColors: { go(SettingsPlace(.terminal, path: TerminalScreen.colors.path)) }, touched: { touchedRow = $0 })
                }
                TerminalScenePreview(screen: .commandLine, touchedRow: touchedRow, hidden: hidden)
            case .inputAndPanes:
                TerminalInputGroup()
                TerminalPanesGroup()
            case .alertsAndSafety:
                TerminalSafetyGroup(fineOpen: fineBinding(.bell))
            case .shellAndNewTerminals:
                TerminalShellGroup()
                TerminalNewTerminalsGroup()
                TerminalClosingGroup()
            }
        }
    }
}

extension TerminalScreen {
    /// The colour of the screen's tile on the home.
    var tint: Color {
        switch self {
        case .styleAndTheme: Color(Tokens.Tile.terminalStyle)
        case .colors: Color(Tokens.Tile.terminalColors)
        case .text: Color(Tokens.Tile.terminalText)
        case .cursor: Color(Tokens.Tile.terminalCursor)
        case .blocks: Color(Tokens.Tile.terminalBlocks)
        case .commandLine: Color(Tokens.Tile.terminalCommandLine)
        case .inputAndPanes: Color(Tokens.Tile.terminalInput)
        case .alertsAndSafety: Color(Tokens.Tile.terminalAlerts)
        case .shellAndNewTerminals: Color(Tokens.Tile.terminalShell)
        }
    }
}
