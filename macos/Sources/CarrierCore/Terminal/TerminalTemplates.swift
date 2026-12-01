import Foundation

/// One split of a template's terminal: the folder it opens in, the command it runs by itself (nil is a plain shell) and the name the person gave it.
/// `id` only ties the pane to a leaf of its terminal's `root`; a started terminal gets ids of its own.
public struct TemplatePane: Equatable, Codable, Sendable {
    public let id: UUID
    public var name: String?
    public var workingDirectory: String
    public var command: String?

    public init(id: UUID = UUID(), name: String? = nil, workingDirectory: String, command: String? = nil) {
        self.id = id
        self.name = name
        self.workingDirectory = workingDirectory
        self.command = command
    }
}

/// One terminal of a template, with the arrangement of its splits. A template keeps one tab per terminal: the one that was open when it was saved.
public struct TemplateTerminal: Equatable, Codable, Sendable {
    public var name: String?
    public var root: SplitNode
    public var panes: [TemplatePane]

    public init(name: String? = nil, root: SplitNode, panes: [TemplatePane]) {
        self.name = name
        self.root = root
        self.panes = panes
    }

    /// The terminal as it can be trusted: a clean name, and only the panes the arrangement holds, once each. Nil when no pane is left.
    fileprivate var cleaned: TemplateTerminal? {
        var seen: Set<UUID> = []
        let unique = panes.filter { seen.insert($0.id).inserted }
        guard let root = root.normalized(validPaneIds: Set(unique.map(\.id))) else { return nil }
        let leaves = Set(root.leafPaneIds)
        let kept = unique.filter { leaves.contains($0.id) }.map { pane in
            var pane = pane
            pane.name = pane.name.flatMap(TerminalSidebarLayout.cleaned)
            pane.command = pane.command.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 }
            return pane
        }
        return TemplateTerminal(name: name.flatMap(TerminalSidebarLayout.cleaned), root: root, panes: kept)
    }
}

/// A saved, named, coloured and iconed list of terminals that starts a terminal group in one step. It lives in `terminal-sidebar.json` (ADR 0061).
public struct TerminalGroupTemplate: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public var name: String
    /// A `ProjectColor` name, checked on read.
    public var color: String
    /// nil is Auto: the colour square.
    public var icon: TerminalIconChoice?
    public var terminals: [TemplateTerminal]

    public init(id: UUID = UUID(), name: String, color: String, icon: TerminalIconChoice? = nil, terminals: [TemplateTerminal]) {
        self.id = id
        self.name = name
        self.color = color
        self.icon = icon
        self.terminals = terminals
    }

    public var projectColor: ProjectColor { ProjectColor(rawValue: color) ?? .blue }

    /// The template as it can be trusted: a name, a colour and an icon that are valid, and its terminals cleaned. Nil when none is left, since there is
    /// nothing to start.
    var cleaned: TerminalGroupTemplate? {
        let terminals = terminals.compactMap(\.cleaned)
        guard terminals.isEmpty == false else { return nil }
        return TerminalGroupTemplate(
            id: id, name: TerminalSidebarLayout.cleaned(name) ?? Copy.terminalGroupNewName(),
            color: ProjectColor(rawValue: color)?.rawValue ?? ProjectColor.blue.rawValue, icon: icon?.sanitised, terminals: terminals)
    }
}

extension TerminalSidebarLayout {
    /// The template a group makes: its name, colour and icon, and each terminal in the group's order with its name, its splits, their folders and commands.
    /// `terminals` are the live terminals, which say the splits. Nil when the group does not exist or holds no terminal.
    public func template(ofGroup id: UUID, terminals: [StandaloneTerminalSummary]) -> TerminalGroupTemplate? {
        guard let group = groups.first(where: { $0.id == id }) else { return nil }
        let byId = Dictionary(terminals.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let kept = members(of: id, in: terminals.map(\.id)).compactMap { terminal -> TemplateTerminal? in
            guard let summary = byId[terminal] else { return nil }
            let tab = summary.activeTab
            return TemplateTerminal(
                name: name(of: terminal) ?? tab.customTitle, root: tab.root,
                panes: tab.orderedPanes.map { TemplatePane(id: $0.id, name: $0.customTitle, workingDirectory: $0.workingDirectory, command: $0.command) })
        }
        guard kept.isEmpty == false else { return nil }
        return TerminalGroupTemplate(name: group.name, color: group.color, icon: group.icon, terminals: kept)
    }

    /// Keeps a template; one with the same name (capitals aside) is replaced where it was, any other goes last.
    public mutating func saveTemplate(_ template: TerminalGroupTemplate) {
        guard let template = template.cleaned else { return }
        if let index = templates.firstIndex(where: { $0.name.caseInsensitiveCompare(template.name) == .orderedSame }) {
            templates[index] = template
        } else {
            templates.append(template)
        }
    }

    public mutating func deleteTemplate(_ id: UUID) { templates.removeAll { $0.id == id } }

    /// Starts a template: makes its group, in the template's name, colour and icon, puts one new terminal in it for each of the template's, named as they
    /// were, and returns the tabs to open for them, in order. Every id is new, so starting a template twice makes two groups that share nothing.
    /// A folder that is gone opens in `fallbackDirectory`; a pane with a command runs it and stays on screen when it ends.
    /// Nil when the template is not here, so a menu that outlived it does nothing.
    public mutating func start(
        _ id: UUID, fallbackDirectory: String = NSHomeDirectory(), directoryExists: (String) -> Bool = isAccessibleTerminalDirectory
    ) -> (group: UUID, tabs: [TerminalTab])? {
        guard let template = templates.first(where: { $0.id == id }) else { return nil }
        let group = createGroup(named: template.name, color: ProjectColor(rawValue: template.color))
        setIcon(template.icon, ofGroup: group)
        var tabs: [TerminalTab] = []
        for source in template.terminals {
            let terminal = UUID()
            var fresh: [UUID: UUID] = [:]
            var panes: [UUID: TerminalPane] = [:]
            for pane in source.panes {
                let paneId = UUID()
                fresh[pane.id] = paneId
                panes[paneId] = TerminalPane(
                    id: paneId, customTitle: pane.name,
                    workingDirectory: resolveWorkingDirectory(pane.workingDirectory, fallback: fallbackDirectory, directoryExists: directoryExists),
                    command: pane.command, waitAfterCommand: pane.command != nil)
            }
            let root = source.root.mappingLeaves { fresh[$0] ?? $0 }
            guard let active = root.leafPaneIds.first else { continue }
            tabs.append(TerminalTab(owner: .terminal(terminal), root: root, panes: panes, activePaneId: active))
            move(terminal, toGroup: group)
            if let name = source.name { renameTerminal(terminal, to: name) }
        }
        return (group, tabs)
    }
}

extension SplitNode {
    /// The same arrangement with every leaf's pane id replaced.
    func mappingLeaves(_ transform: (UUID) -> UUID) -> SplitNode {
        switch self {
        case .leaf(let id): .leaf(transform(id))
        case .split(let axis, let ratio, let first, let second):
            .split(axis: axis, ratio: ratio, first: first.mappingLeaves(transform), second: second.mappingLeaves(transform))
        }
    }
}

/// The `+` menu of the Terminal section: New Terminal and New Group; then New Group from Template, which lists the templates with their colour and how many
/// terminals each has, and Delete Template, which lists them again. With no templates both say so in a line that is off.
public func terminalAddMenu(templates: [TerminalGroupTemplate], bundle: Bundle? = nil, locale: Locale = .current) -> [[TerminalMenuItem]] {
    func lines(_ action: (UUID) -> TerminalMenuAction) -> [TerminalMenuItem] {
        guard templates.isEmpty == false else {
            let none = Copy.terminalTemplateNone(bundle: bundle, locale: locale)
            return [TerminalMenuItem(none, .circle, nil, disabledReason: none)]
        }
        return templates.map { template in
            TerminalMenuItem(
                Copy.terminalTemplateItem(name: template.name, count: template.terminals.count, bundle: bundle, locale: locale), .circleFilled, action(template.id),
                color: template.projectColor)
        }
    }
    return [
        [
            TerminalMenuItem(Copy.terminalNewButton(bundle: bundle, locale: locale), .terminal, .newTerminal),
            TerminalMenuItem(Copy.terminalGroupNew(bundle: bundle, locale: locale), .folderPlus, .newGroup),
        ],
        [
            TerminalMenuItem(Copy.terminalTemplateNew(bundle: bundle, locale: locale), .layoutGrid, nil, children: lines { .startTemplate($0) }),
            TerminalMenuItem(Copy.terminalTemplateDelete(bundle: bundle, locale: locale), .trash, nil, children: lines { .deleteTemplate($0) }),
        ],
    ]
}

/// The one question starting a template asks, which says how many terminals it opens: a command that starts by itself is a surprise.
public func terminalTemplateStartQuestion(_ template: TerminalGroupTemplate, bundle: Bundle? = nil, locale: Locale = .current) -> Question {
    Question(
        title: Copy.terminalTemplateStartTitle(count: template.terminals.count, bundle: bundle, locale: locale),
        message: Copy.terminalTemplateStartMessage(name: template.name, bundle: bundle, locale: locale),
        confirm: Copy.terminalTemplateStartConfirm(bundle: bundle, locale: locale))
}
