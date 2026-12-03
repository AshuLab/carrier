import CarrierCore
import CarrierUI
import SwiftUI

/// Settings page for the embedded terminal (docs/specs/terminal-settings-by-type.md): a home of nine cards in three families, and a screen for each (`TerminalScreen`), each
/// a place of the window's history (‹ ›) as Dictation's are. A screen is its subsections, in `TerminalSettingsTable`'s order, over the pinned preview of the screens that have one (`SectionScreen`'s `pinned`); each group is its own file, so the
/// groups a later change adds do not grow this one. Blocks and Command line say why they are hidden while the style is Classic or Shell integration is off, with the button that
/// fixes it (`terminalHiddenCauses`); the find bar's subsection stays, under a preview that draws only its Search mode. The page's Reset is the toolbar's, on the home and on every screen. The page draws no pointer-over effect and
/// no tooltip (`\.pointerEffects`), gives every row its ↺ (`\.settingsRestore`, `TerminalRestore`), each screen its "Restore section" (a hidden Blocks screen has none) and each card its "N changes".
struct TerminalTabView: View {
    /// Where the page is: nothing for the home, or the path of one of its screens.
    var place = SettingsPlace(.terminal)
    var go: (SettingsPlace) -> Void = { _ in }
    // read so the page redraws when the style or Shell integration changes, whoever changes it (the notices' buttons set them)
    @AppStorage(Preference.terminalStyle) private var style
    @AppStorage(Preference.terminalShellIntegration) private var integration
    @Environment(\.settingsHeaderAction) private var headerAction
    @State private var owner = UUID()
    /// Counted again whenever a preference changes, so the pills and the Restore section button follow the values.
    @State private var changed = 0
    /// Whether the pinned preview is collapsed: one for every screen that has it, view state of the page and not a preference.
    @State private var previewCollapsed = false
    /// Which subsections have their "Fine tuning" open: closed until opened, and opened for the row a search chose when that row is fine.
    @State private var fine = FineTuningState()
    /// The cursor preview's "Window without focus": on when the person changes or focuses "Cursor outline when unfocused", and off by hand.
    @State private var windowWithoutFocus = false
    /// The blocks preview's "Simulate: pointer over a block": on when the person changes or focuses a hover row, the bar or an action, and off by hand.
    @State private var pointerOverBlock = false
    /// The command line preview's mode, list and simulations: moved to what a row edits when the person changes or focuses it, and set by hand.
    @State private var commandLine = TerminalCommandLinePreviewState()
    @Environment(\.settingsTargetRow) private var targetRow

    private var screen: TerminalScreen? { place.path.first.flatMap(TerminalScreen.init(rawValue:)) }
    private var hidden: [TerminalHiddenCause] { terminalHiddenCauses(style: style, integration: integration) }
    /// A card's thumbnail of its screen's preview, drawn small by the preview engine.
    private static let thumbnailSize = CGSize(width: 138, height: 84)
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
        .environment(\.pointerEffects, false)
        .environment(\.settingsRestore, Self.rowRestore)
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in changed += 1 }
        .onChange(of: screen, initial: true) { publishBack() }
        .onChange(of: targetRow, initial: true) { if let targetRow { fine.reveal(rowID: targetRow) } }
        .onDisappear { headerAction?.clear(owner) }
    }

    /// Whether a subsection's Fine tuning is open: by hand, or because the row a search is taking the person to is in it (at once, so the page can scroll to it).
    private func fineBinding(_ subsection: TerminalSubsection) -> Binding<Bool> {
        var chosen = FineTuningState()
        if let targetRow { chosen.reveal(rowID: targetRow) }
        return Binding(get: { fine.isOpen(subsection) || chosen.isOpen(subsection) }, set: { fine.set(subsection, open: $0) })
    }

    /// The way back to the home is in the toolbar, as "‹ Terminal", while a screen is open.
    private func publishBack() {
        guard screen != nil else {
            headerAction?.clear(owner)
            return
        }
        headerAction?.set(owner, title: SettingsPage.terminal.title(), icon: .chevronLeft, active: false) { go(SettingsPlace(.terminal)) }
    }

    // MARK: the home

    private var home: some View {
        SettingsPageBody(reset: reset) {
            ForEach(TerminalFamily.allCases, id: \.self) { family in
                SettingsGroup(id: family.rawValue, title: family.title(), card: false) {
                    // the screens with no preview are compact cards, side by side in their own row
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Tokens.Space.s12, alignment: .top), count: family == .behavior ? 3 : 2), spacing: Tokens.Space.s12) {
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
            title: screen.title(), detail: screen.detail(), icon: screen.icon, tint: screen.tint, compact: screen.hasPreview == false,
            changes: terminalScreenIsHidden(screen, hidden: hidden) ? 0 : TerminalRestore.count(of: screen),
            action: { go(SettingsPlace(.terminal, path: screen.path)) },
            status: { if terminalScreenIsHidden(screen, hidden: hidden) { notice(screen, compact: true) } },
            thumbnail: { thumbnail(screen) }
        )
    }

    /// The preview of the screens that have one, drawn small: what the pinned preview draws, from the same configuration.
    @ViewBuilder private func thumbnail(_ screen: TerminalScreen) -> some View {
        switch screen {
        case .styleAndTheme: TerminalSceneThumbnail(scene: style == .classic ? .classicStyle : .carrierStyle, size: Self.thumbnailSize)
        case .colors: TerminalSceneThumbnail(scene: .colors, size: Self.thumbnailSize)
        case .text: TerminalSceneThumbnail(scene: .text, size: Self.thumbnailSize)
        case .cursor: TerminalSceneThumbnail(scene: .cursor, size: Self.thumbnailSize)
        case .blocks: if terminalScreenIsHidden(.blocks, hidden: hidden) == false { TerminalSceneThumbnail(scene: .blocks, size: Self.thumbnailSize) }
        case .commandLine: if terminalScreenIsHidden(.commandLine, hidden: hidden) == false { TerminalSceneThumbnail(scene: .commandLine, size: Self.thumbnailSize) }
        default: EmptyView()
        }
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
            restore: visible.isEmpty ? nil : (TerminalRestore.count(of: visible) > 0, { TerminalRestore.restore(visible) }),
            pinned: {
                switch screen {
                case .styleAndTheme: TerminalStylePreview(collapsed: $previewCollapsed)
                case .colors: TerminalScenePreview(screen: .colors, scene: .colors, collapsed: $previewCollapsed) {}
                case .text: TerminalScenePreview(screen: .text, scene: .text, collapsed: $previewCollapsed) {}
                case .cursor: TerminalCursorPreview(windowWithoutFocus: $windowWithoutFocus, collapsed: $previewCollapsed)
                // hidden, Blocks shows only its notice: no preview; Command line keeps the Search mode, for its find bar
                case .blocks: if terminalScreenIsHidden(.blocks, hidden: hidden) == false { TerminalBlocksPreview(pointerOver: $pointerOverBlock, collapsed: $previewCollapsed) }
                case .commandLine: TerminalCommandLinePreview(state: $commandLine, collapsed: $previewCollapsed, hidden: hidden)
                default: EmptyView()
                }
            }
        ) {
            if terminalScreenIsHidden(screen, hidden: hidden) { SettingsGroup(title: "") { notice(screen) } }
            switch screen {
            case .styleAndTheme:
                TerminalStyleGroup()
                TerminalThemeGroup()
                TerminalWindowGroup()
                TerminalLegibilityGroup()
            case .colors:
                TerminalColorsGroup(searchFineOpen: fineBinding(.search))
            case .text:
                TerminalTypographyGroup(stylesFineOpen: fineBinding(.lineHeightAndStyles))
                TerminalFallbackFontsGroup()
            case .cursor:
                TerminalCursorGroup(shapeFineOpen: fineBinding(.cursorShape), touched: { if $0 == "unfocused-cursor-stroke" { windowWithoutFocus = true } })
            case .blocks:
                if terminalScreenIsHidden(.blocks, hidden: hidden) == false {
                    TerminalBlocksGroup(
                        fine: fineBinding, touched: { if TerminalSettingsTable.simulatesPointerOverBlock.contains($0) { pointerOverBlock = true } })
                }
            case .commandLine:
                if terminalScreenIsHidden(.commandLine, hidden: hidden) == false { TerminalCommandLineGroup(fine: fineBinding, touched: { commandLine.touch(rowID: $0) }) }
                if terminalSubsectionIsVisible(.find, hidden: hidden) {
                    TerminalFindGroup(
                        fineOpen: fineBinding(.find), openColors: { go(SettingsPlace(.terminal, path: TerminalScreen.colors.path)) }, touched: { commandLine.touch(rowID: $0) })
                }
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
