import Foundation

/// An action of the Terminal menu the palette offers on the open terminal. Its key is the menu's own, not the table's, and the app runs it as the menu item does
/// (`MainMenuShortcutsTests` pins that each has an item with this key).
public enum PaletteTerminalAction: String, CaseIterable {
    case rename, newTab, splitRight, splitDown, zoomPane, closePane, drawer

    /// As the Terminal menu writes it.
    public var key: String {
        switch self {
        case .rename: "F2"
        case .newTab: "⌘T"
        case .splitRight: "⌘D"
        case .splitDown: "⇧⌘D"
        case .zoomPane: "⇧⌘↵"
        case .closePane: "⇧⌘W"
        case .drawer: "⌃⌘T"
        }
    }

    func title(_ input: PaletteInput) -> String {
        let (bundle, locale) = (input.bundle, input.locale)
        return switch self {
        case .rename: Copy.paletteActionRenameTerminal(bundle: bundle, locale: locale)
        case .newTab: Copy.paletteActionNewTerminalTab(bundle: bundle, locale: locale)
        case .splitRight: Copy.paletteActionSplitRight(bundle: bundle, locale: locale)
        case .splitDown: Copy.paletteActionSplitDown(bundle: bundle, locale: locale)
        case .zoomPane: Copy.paletteActionZoomPane(bundle: bundle, locale: locale)
        case .closePane: Copy.paletteActionClosePane(bundle: bundle, locale: locale)
        case .drawer: Copy.paletteActionToggleDrawer(bundle: bundle, locale: locale)
        }
    }

    var icon: AppIcon {
        switch self {
        case .rename: .pencil
        case .newTab: .plus
        case .splitRight: .layoutColumns
        case .splitDown: .layoutRows
        case .zoomPane: .arrowsMaximize
        case .closePane: .close
        case .drawer: .squareTerminal
        }
    }
}

/// The actions on what is open: on a session, the six of the shortcut table (keys as the person set them); on a terminal, the seven of the Terminal menu.
/// With neither open, none.
let openActionsSource = PaletteSource(order: 60) { input in
    switch input.selection {
    case .session:
        let bundle = input.bundle, locale = input.locale
        let actions: [(command: ShortcutCommand, icon: AppIcon, title: String)] = [
            (.stopAgent, .stopCircle, Copy.paletteActionStopAgent(bundle: bundle, locale: locale)),
            (.archiveSession, .archive, Copy.paletteActionArchiveSession(bundle: bundle, locale: locale)),
            (.search, .search, Copy.paletteActionSearchSessions(bundle: bundle, locale: locale)),
            (.focusBox, .messageDots, Copy.paletteActionFocusBox(bundle: bundle, locale: locale)),
            (.copyAnswer, .copy, Copy.paletteActionCopyAnswer(bundle: bundle, locale: locale)),
            (.foldTools, .arrowsMinimize, Copy.paletteActionFoldTools(bundle: bundle, locale: locale)),
        ]
        return actions.map { action in
            PaletteRow(
                id: "session.\(action.command.rawValue)", icon: action.icon, title: action.title, key: input.table.combo(for: action.command)?.text,
                run: { context in action.command.action.map(context.perform) })
        }
    case .terminal:
        return PaletteTerminalAction.allCases.map { action in
            PaletteRow(id: "terminal.\(action.rawValue)", icon: action.icon, title: action.title(input), key: action.key, run: { $0.terminal(action) })
        }
    default:
        return []
    }
}
