import Foundation

/// The standalone terminals of `--fixture`: a dozen in the fixture's own folder (`<home>/terminals/`, removed with the home), so the list shows long names,
/// a long path, loose terminals and ones with several splits, and four groups: two open, one folded and one empty.
/// The group `Servers` is pinned, and `engine logs` is a pinned terminal inside a group. Two templates, `Web stack` (two terminals, one with a split) and `Docs`, start from `+`.
/// Only the registry and the layout are made: no shell starts until a person opens one, and a pane's title stands for the program its shell would have set, so nothing a title names is ever run.
/// Three terminals have a made-up status (`lastCommands` by pane id, `unread` by terminal id): one that ended well and is read, one that failed, one that ended unread.
/// Three have made-up processes (`processes` by pane id, read through `fixtureTerminalProcess`): a program that runs, one that serves two ports and an ssh to a host, each with a pid.
/// The first terminal's program is a Claude Code that the made-up `claude agents --json` of `fixtureTerminalProcess` says waits at a permission prompt: it needs you.
/// Each line of the hover tooltip shows in some row: `web` (program with its pid, ports, panes, git changes and commits to push), `build macOS` and `api` (last command, ending well and failed) and `ssh staging` (host).
public func fixtureTerminals(
    home: String
) -> (registry: TerminalRegistry, layout: TerminalSidebarLayout, lastCommands: [UUID: TerminalLastCommand], unread: Set<UUID>, processes: [UUID: TTYProcesses]) {
    var registry = TerminalRegistry()
    var layout = TerminalSidebarLayout()
    var lastCommands: [UUID: TerminalLastCommand] = [:]
    var unread: Set<UUID> = []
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
    /// `ended` is the last command of the first pane: its text, exit code and minutes ago; `isUnread` is whether it ended while nobody looked.
    @discardableResult
    func terminal(_ name: String?, _ panes: [(title: String, folder: String)], group: UUID? = nil, icon: TerminalIconChoice? = nil, ended: (command: String, exit: Int, minutesAgo: Int)? = nil, isUnread: Bool = false, running: (program: String, arguments: [String], minutesAgo: Int, ports: [Int])? = nil, secondTab: (title: String, folder: String)? = nil) -> UUID {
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
                processes: [SampledProcess(name: running.program, startedAt: started, foreground: true, arguments: running.arguments, pid: running.program == "claude" ? fixtureClaudePid : 4_800 + Int32(processes.count) * 17)],
                ports: running.ports)
        }
        if isUnread { unread.insert(id) }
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
    let engineLogs = terminal("engine logs", [("tail -f engine.log", "carrier/engine")], group: carrier, ended: ("pnpm test", 0, 1), isUnread: true)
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
    return (registry, layout, lastCommands, unread, processes)
}

/// The git state of `--fixture`'s terminals: four folders of `<home>/terminals/` are repositories (a `HEAD` file, no `.git` to run anything in) and a runner answers
/// their `git status` from text, so the rows show a branch with changes and commits to push, one with changes, a clean one and a long branch name that is cut.
@MainActor public func fixtureTerminalGit(home: String) -> TerminalGitModel {
    let repositories: [String: (branch: String, status: String)] = [
        "carrier": ("feat/terminal-sidebar", "# branch.ab +2 -0\n1 .M N... 100644 100644 100644 a b macos/App.swift\n"),
        "web": ("main", "1 .M N... 100644 100644 100644 a b package.json\n"),
        "api": ("fix/session-token-refresh", ""),
        "docs": ("feat/a-branch-name-so-long-that-the-row-has-to-cut-it-before-the-end", "# branch.ab +1 -0\n"),
    ]
    for (name, repository) in repositories {
        let git = home + "/terminals/" + name + "/.git"
        try? FileManager.default.createDirectory(atPath: git, withIntermediateDirectories: true)
        try? Data("ref: refs/heads/\(repository.branch)\n".utf8).write(to: URL(fileURLWithPath: git + "/HEAD"))
    }
    return TerminalGitModel(sampler: GitSampler(runner: FixtureGitRunner(statuses: repositories.mapValues(\.status)), git: "git"))
}

/// The pid of the fixture's Claude Code, which its made-up `claude agents --json` lists as waiting at a permission prompt.
private let fixtureClaudePid: Int32 = 4242

/// The process model of `--fixture`: each pane's tty is its own id and the sampler answers from `processes`, so no tty is read and the rows show a running
/// program, ports, a remote shell and a Claude Code that waits for you from made-up data; the Claude poll answers from text and starts nothing.
@MainActor public func fixtureTerminalProcess(_ processes: [UUID: TTYProcesses], status: TerminalStatusModel) -> TerminalProcessModel {
    let agents = TerminalAgentModel(runner: FixtureClaudeRunner(), claude: "claude", status: status)
    return TerminalProcessModel(
        sampler: FixtureProcessSampler(byTTY: Dictionary(uniqueKeysWithValues: processes.map { ($0.key.uuidString, $0.value) })), status: status, agents: agents
    ) { $0.uuidString }
}

/// Answers `claude agents --json` with a session that waits at a permission prompt and one that works, as recorded; it starts nothing.
private struct FixtureClaudeRunner: ProcessRunner {
    func run(_ command: ProcessCommand) async throws -> ProcessResult {
        ProcessResult(
            output: """
                [{"pid":\(fixtureClaudePid),"kind":"interactive","status":"waiting","waitingFor":"permission prompt","name":"fixture"},\
                {"pid":4243,"kind":"interactive","status":"busy","name":"another"}]
                """, status: 0)
    }

    func spawnDetached(_ command: ProcessCommand, log: String) throws -> any SpawnedProcess { throw CocoaError(.featureUnsupported) }
    func detectShell() async -> Detection? { nil }
}

private struct FixtureProcessSampler: ProcessSampler {
    let byTTY: [String: TTYProcesses]

    func sample(ttys: [String]) throws -> [String: TTYProcesses] { byTTY.filter { ttys.contains($0.key) } }
}

/// Answers `git -C <repository> status` with the text kept for that repository's folder name; it starts nothing.
private struct FixtureGitRunner: ProcessRunner {
    let statuses: [String: String]

    func run(_ command: ProcessCommand) async throws -> ProcessResult {
        let name = command.arguments.dropFirst(2).first.map { URL(fileURLWithPath: $0).lastPathComponent }
        return ProcessResult(output: name.flatMap { statuses[$0] } ?? "", status: 0)
    }

    func spawnDetached(_ command: ProcessCommand, log: String) throws -> any SpawnedProcess { throw CocoaError(.featureUnsupported) }
    func detectShell() async -> Detection? { nil }
}
