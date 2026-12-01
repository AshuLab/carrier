import Foundation

/// The standalone terminals of `--fixture`: a dozen in the fixture's own folder (`<home>/terminals/`, removed with the home), so the list shows long names,
/// a long path, loose terminals and ones with several splits, and four groups: two open, one folded and one empty. Only the registry and the layout are
/// made: no shell starts until a person opens one, and a pane's title stands for the program its shell would have set, so nothing a title names is ever run.
public func fixtureTerminals(home: String) -> (registry: TerminalRegistry, layout: TerminalSidebarLayout) {
    var registry = TerminalRegistry()
    var layout = TerminalSidebarLayout()
    let carrier = layout.createGroup(named: "Carrier")
    let servers = layout.createGroup(named: "Servers")
    let scratch = layout.createGroup(named: "Scratch")
    layout.setCollapsed(scratch, true)
    layout.createGroup(named: "Ideas")
    let root = home + "/terminals"
    func folder(_ path: String) -> String {
        let full = root + "/" + path
        try? FileManager.default.createDirectory(atPath: full, withIntermediateDirectories: true)
        return full
    }
    /// One terminal: its panes are (title, folder) pairs, the first being the terminal's own, and `name` is the person's rename of the terminal, if any.
    func terminal(_ name: String?, _ panes: [(title: String, folder: String)], group: UUID? = nil) {
        let id = UUID()
        let owner = TerminalOwner.terminal(id)
        let first = panes[0]
        let tab = registry.openTab(owner: owner, spec: TerminalLaunchSpec(workingDirectory: folder(first.folder), title: first.title), activate: false)
        registry.renameTab(id: tab.id, customTitle: name)
        if let group { layout.move(id, toGroup: group) }
        for pane in panes.dropFirst() {
            registry.splitPane(tab.activePaneId, edge: .trailing, spec: TerminalLaunchSpec(workingDirectory: folder(pane.folder), title: pane.title), activate: false)
        }
    }
    terminal(nil, [("claude", "carrier"), ("zsh", "carrier")], group: carrier)
    terminal("build macOS", [("swift build", "carrier/macos")], group: carrier)
    terminal("engine logs", [("tail -f engine.log", "carrier/engine")], group: carrier)
    terminal("web", [("pnpm dev", "web"), ("tail -f web.log", "web/logs"), ("git status", "web")], group: servers)
    terminal(nil, [("pnpm dev", "api")], group: servers)
    terminal(nil, [("zsh", "scratch")], group: scratch)
    terminal("ssh staging", [("ssh staging", "scratch")], group: servers)
    terminal("A very long terminal name that no sidebar is wide enough to show whole", [("zsh", "scratch")], group: scratch)
    terminal(nil, [("zsh", "clients/acme-corporation/projects/payments-platform/services/ledger-reconciliation/packages/core/src/main/kotlin")], group: scratch)
    terminal("release notes", [("git log --oneline", "carrier")])
    terminal("docs preview", [("pnpm dev", "docs"), ("zsh", "docs")])
    terminal(nil, [("zsh", "downloads")])
    return (registry, layout)
}
