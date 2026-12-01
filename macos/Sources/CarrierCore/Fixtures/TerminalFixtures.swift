import Foundation

/// The standalone terminals of `--fixture`: a dozen in the fixture's own folder (`<home>/terminals/`, removed with the home), so the list shows long names,
/// a long path, loose terminals and ones with several splits, and four groups: two open, one folded and one empty.
/// The group `Servers` is pinned, and `engine logs` is a pinned terminal inside a group. Two templates, `Web stack` (two terminals, one with a split) and `Docs`, start from `+`.
/// Only the registry and the layout are made: no shell starts until a person opens one, and a pane's title stands for the program its shell would have set, so nothing a title names is ever run.
/// Three terminals have a made-up last command (`lastCommands` by pane id): two that ended well and one that failed.
/// Three have made-up processes (`processes` by pane id, read through `fixtureTerminalProcess`): a program that runs, one that serves two ports and an ssh to a host, each with a pid.
/// The first terminal's program is a Claude Code, which gets its icon.
/// Each line of the hover tooltip shows in some row: `web` (program with its pid and panes), `build macOS` and `api` (last command, ending well and failed) and `ssh staging` (host).
public func fixtureTerminals(
    home: String
) -> (registry: TerminalRegistry, layout: TerminalSidebarLayout, lastCommands: [UUID: TerminalLastCommand], processes: [UUID: TTYProcesses]) {
    var registry = TerminalRegistry()
    var layout = TerminalSidebarLayout()
    var lastCommands: [UUID: TerminalLastCommand] = [:]
    var processes: [UUID: TTYProcesses] = [:]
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
    // icons: a built-in mark on a group and a terminal, an uploaded image on a group and a terminal (stored in the fixture's own icons folder)
    let uploaded = FixtureServer.fixtureProjectIconImage().flatMap { try? ProjectIconStore.terminalIcons(folder: home).save(cgImage: $0) }
    layout.setIcon(TerminalIconChoice(mark: .bolt), ofGroup: servers)
    if let uploaded { layout.setIcon(TerminalIconChoice(image: uploaded), ofGroup: carrier) }
    /// One terminal: its panes are (title, folder) pairs, the first being the terminal's own, and `name` is the person's rename of the terminal, if any.
    /// `running` is the program in the foreground of the first pane: its name, argv, minutes since it started and the ports it listens on.
    /// `secondTab` is a second tab of one split, after the first tab's splits.
    /// `ended` is the last command of the first pane: its text, exit code and minutes ago.
    @discardableResult
    func terminal(_ name: String?, _ panes: [(title: String, folder: String)], group: UUID? = nil, icon: TerminalIconChoice? = nil, ended: (command: String, exit: Int, minutesAgo: Int)? = nil, running: (program: String, arguments: [String], minutesAgo: Int, ports: [Int])? = nil, secondTab: (title: String, folder: String)? = nil) -> UUID {
        let id = UUID()
        let owner = TerminalOwner.terminal(id)
        let first = panes[0]
        let tab = registry.openTab(owner: owner, spec: TerminalLaunchSpec(workingDirectory: folder(first.folder), title: first.title), activate: false)
        registry.renameTab(id: tab.id, customTitle: name)
        if let ended {
            lastCommands[tab.activePaneId] = TerminalLastCommand(
                command: ended.command, exitCode: ended.exit, durationNanos: 42_000_000_000, endedAt: Date().addingTimeInterval(-Double(ended.minutesAgo) * 60))
        }
        if let running {
            let started = Date().addingTimeInterval(-Double(running.minutesAgo) * 60)
            processes[tab.activePaneId] = TTYProcesses(
                processes: [SampledProcess(name: running.program, startedAt: started, foreground: true, arguments: running.arguments, pid: 4_800 + Int32(processes.count) * 17)],
                ports: running.ports)
        }
        if let group { layout.move(id, toGroup: group) }
        if let icon { layout.setIcon(icon, ofTerminal: id) }
        for pane in panes.dropFirst() {
            registry.splitPane(tab.activePaneId, edge: .trailing, spec: TerminalLaunchSpec(workingDirectory: folder(pane.folder), title: pane.title), activate: false)
        }
        if let secondTab {
            registry.openTab(owner: owner, spec: TerminalLaunchSpec(workingDirectory: folder(secondTab.folder), title: secondTab.title), activate: false)
        }
        return id
    }
    terminal(nil, [("claude", "carrier"), ("zsh", "carrier")], group: carrier, running: ("claude", ["claude"], 41, []))
    terminal("build macOS", [("swift build", "carrier/macos")], group: carrier, ended: ("swift build", 0, 2))
    // a pinned terminal inside a group: two rows, under Pinned and in its group
    let engineLogs = terminal("engine logs", [("tail -f engine.log", "carrier/engine")], group: carrier, ended: ("pnpm test", 0, 1))
    layout.setPinned([engineLogs], true)
    // two tabs, the first with three splits: the list shows a tab row for each and opens each on its own splits
    terminal("web", [("pnpm dev", "web"), ("tail -f web.log", "web/logs"), ("git status", "web")], group: servers, running: ("node", ["node", "dev"], 12, [3000, 3001]), secondTab: ("pnpm test", "web"))
    terminal(nil, [("pnpm dev", "api")], group: servers, ended: ("pnpm dev", 1, 3))
    terminal(nil, [("zsh", "scratch")], group: scratch)
    terminal("ssh staging", [("ssh staging", "scratch")], group: servers, running: ("ssh", ["ssh", "-J", "jump.example.com", "deploy@staging.example.com"], 134, []))
    terminal("A very long terminal name that no sidebar is wide enough to show whole", [("zsh", "scratch")], group: scratch)
    terminal(nil, [("zsh", "clients/acme-corporation/projects/payments-platform/services/ledger-reconciliation/packages/core/src/main/kotlin")], group: scratch)
    terminal("release notes", [("git log --oneline", "carrier")], icon: TerminalIconChoice(mark: .star))
    terminal("docs preview", [("pnpm dev", "docs"), ("zsh", "docs")], icon: TerminalIconChoice(mark: .brain))
    terminal(nil, [("zsh", "downloads")], icon: uploaded.map { TerminalIconChoice(image: $0) })
    layout.setGroupPinned(servers, true)
    // two templates, whose commands are harmless echoes so starting one in the fixture runs nothing that matters
    let (apiLogs, apiShell, webShell, docsShell) = (UUID(), UUID(), UUID(), UUID())
    layout.templates = [
        TerminalGroupTemplate(
            name: "Web stack", color: ProjectColor.blue.rawValue, icon: TerminalIconChoice(mark: .bolt),
            terminals: [
                TemplateTerminal(
                    name: "api", root: .split(axis: .horizontal, ratio: 0.5, first: .leaf(apiShell), second: .leaf(apiLogs)),
                    panes: [
                        TemplatePane(id: apiShell, workingDirectory: folder("api"), command: "echo api started"),
                        TemplatePane(id: apiLogs, name: "logs", workingDirectory: folder("api/logs")),
                    ]),
                TemplateTerminal(name: "web", root: .leaf(webShell), panes: [TemplatePane(id: webShell, workingDirectory: folder("web"), command: "echo web started")]),
            ]),
        TerminalGroupTemplate(
            name: "Docs", color: ProjectColor.green.rawValue,
            terminals: [TemplateTerminal(root: .leaf(docsShell), panes: [TemplatePane(id: docsShell, workingDirectory: folder("docs"))])]),
    ]
    return (registry, layout, lastCommands, processes)
}

/// The process model of `--fixture`: each pane's tty is its own id and the sampler answers from `processes`, so no tty is read and the rows show a running
/// program, ports, a remote shell and a Claude Code from made-up data.
@MainActor public func fixtureTerminalProcess(_ processes: [UUID: TTYProcesses]) -> TerminalProcessModel {
    return TerminalProcessModel(
        sampler: FixtureProcessSampler(byTTY: Dictionary(uniqueKeysWithValues: processes.map { ($0.key.uuidString, $0.value) }))
    ) { $0.uuidString }
}

private struct FixtureProcessSampler: ProcessSampler {
    let byTTY: [String: TTYProcesses]

    func sample(ttys: [String]) throws -> [String: TTYProcesses] { byTTY.filter { ttys.contains($0.key) } }
}
