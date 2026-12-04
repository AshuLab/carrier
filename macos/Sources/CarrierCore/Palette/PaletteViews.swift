import Foundation

/// Go to a view of the app: the five of the shortcut table, Usage and Settings. A key is the one the table has now, not the default.
let viewsSource = PaletteSource(order: 10) { input in
    let views: [(command: ShortcutCommand, selection: Selection, icon: AppIcon)] = [
        (.home, .home, .home), (.sessions, .sessions, .messages), (.terminal, .terminals, .terminal), (.carrier, .carrier, .send), (.archive, .archive, .archive),
    ]
    let tabled = views.map { view in
        PaletteRow(
            id: "view.\(view.command.rawValue)", icon: view.icon, title: view.command.title(bundle: input.bundle, locale: input.locale),
            key: input.table.combo(for: view.command)?.text, browse: browseStep(of: view.command, input), run: { $0.shell.selection = view.selection })
    }
    return tabled + [
        PaletteRow(id: "view.usage", icon: .chartBar, title: Copy.sidebarUsage(bundle: input.bundle, locale: input.locale), run: { $0.shell.selection = .usage }),
        // Settings keeps the system's ⌘, (the table cannot have it), so its key is fixed
        PaletteRow(
            id: "view.settings", icon: .settings, title: Copy.sidebarSettings(bundle: input.bundle, locale: input.locale), key: KeyCombo(key: ",", modifiers: .command)?.text,
            run: { $0.showSettings(nil, nil) }),
    ]
}
