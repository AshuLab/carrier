import Foundation

/// A named, coloured and collapsible header of the Terminal list that collects standalone terminals. It owns no terminal and no folder, and it is flat.
public struct TerminalGroup: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public var name: String
    /// A `ProjectColor` name, checked on read.
    public var color: String
    public var collapsed: Bool
    /// nil is Auto: the colour square.
    public var icon: TerminalIconChoice?

    public var projectColor: ProjectColor { ProjectColor(rawValue: color) ?? .blue }
}

/// What the sidebar keeps about one terminal, by the owner id of `.terminal(id)`.
public struct TerminalSidebarEntry: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public var groupId: UUID?
    /// A `ProjectColor` name of a loose terminal, checked on read; a terminal in a group wears its group's.
    public var color: String?
    /// nil is Auto: the process icon.
    public var icon: TerminalIconChoice?

    /// An entry that says nothing is not kept.
    var isEmpty: Bool { groupId == nil && color == nil && icon == nil }
}

/// The terminal list's own state, in `<Carrier folder>/app/state/terminal-sidebar.json` (ADR 0061):
/// the groups in display order and which terminal is in which. Arrays, never `[UUID: _]`, so the file reads the same everywhere.
public struct TerminalSidebarLayout: Equatable, Codable, Sendable, VersionedState {
    public static let currentSchemaVersion = 1
    /// The file's name, beside `terminals.json`.
    public static let fileName = "terminal-sidebar.json"
    /// The longest name a group keeps.
    public static let nameLimit = 80

    public var schemaVersion = Self.currentSchemaVersion
    public var groups: [TerminalGroup] = []
    public var terminals: [TerminalSidebarEntry] = []

    public init() {}

    public func groupId(of terminal: UUID) -> UUID? {
        terminals.first { $0.id == terminal }?.groupId.flatMap { id in groups.contains { $0.id == id } ? id : nil }
    }

    /// What the terminal's row wears: its group's colour when it is in a group, else its own, and its own icon.
    public func look(of terminal: UUID) -> TerminalLook {
        let entry = terminals.first { $0.id == terminal }
        let color = groupId(of: terminal).flatMap { id in groups.first { $0.id == id }?.projectColor } ?? entry?.color.flatMap(ProjectColor.init(rawValue:))
        return TerminalLook(color: color, icon: entry?.icon?.content)
    }

    /// The uploaded images the layout names, so the ones no longer named can be deleted.
    public var imageNames: Set<String> {
        Set((groups.compactMap(\.icon) + terminals.compactMap(\.icon)).compactMap { icon in
            if case .image(let name) = icon.content { name } else { nil }
        })
    }

    /// A name as it is kept: control characters out, trimmed and capped; nil when nothing is left.
    public static func cleaned(_ name: String) -> String? {
        let text = String(name.unicodeScalars.filter { CharacterSet.controlCharacters.contains($0) == false })
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : String(text.prefix(nameLimit))
    }

    /// Adds a group at the end, in the next colour of the cycle, and returns its id; an empty name is the default one.
    @discardableResult
    public mutating func createGroup(named name: String = Copy.terminalGroupNewName(), color: ProjectColor? = nil) -> UUID {
        let group = TerminalGroup(
            id: UUID(), name: Self.cleaned(name) ?? Copy.terminalGroupNewName(),
            color: (color ?? Self.cycleColor(groups.count)).rawValue, collapsed: false
        )
        groups.append(group)
        return group.id
    }

    /// Renames a group; a name that is empty once cleaned leaves it as it was.
    public mutating func renameGroup(_ id: UUID, to name: String) {
        guard let index = groups.firstIndex(where: { $0.id == id }), let name = Self.cleaned(name) else { return }
        groups[index].name = name
    }

    public mutating func setCollapsed(_ id: UUID, _ collapsed: Bool) {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return }
        groups[index].collapsed = collapsed
    }

    /// Puts a terminal in a group, or takes it out with `nil`; a group that does not exist leaves the terminal where it was.
    public mutating func move(_ terminal: UUID, toGroup groupId: UUID?) {
        if let groupId, groups.contains(where: { $0.id == groupId }) == false { return }
        edit(terminal) { $0.groupId = groupId }
    }

    /// Gives a terminal its own icon, or Auto with `nil`.
    public mutating func setIcon(_ icon: TerminalIconChoice?, ofTerminal terminal: UUID) { edit(terminal) { $0.icon = icon?.sanitised } }

    /// Gives a loose terminal its own colour, or none with `nil`.
    public mutating func setColor(_ color: ProjectColor?, ofTerminal terminal: UUID) { edit(terminal) { $0.color = color?.rawValue } }

    public mutating func setIcon(_ icon: TerminalIconChoice?, ofGroup id: UUID) {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return }
        groups[index].icon = icon?.sanitised
    }

    public mutating func setColor(_ color: ProjectColor, ofGroup id: UUID) {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return }
        groups[index].color = color.rawValue
    }

    /// Changes what is kept about one terminal, adding its entry when it has none and dropping it when it ends up saying nothing.
    private mutating func edit(_ terminal: UUID, _ change: (inout TerminalSidebarEntry) -> Void) {
        var entry = terminals.first { $0.id == terminal } ?? TerminalSidebarEntry(id: terminal)
        terminals.removeAll { $0.id == terminal }
        change(&entry)
        if entry.isEmpty == false { terminals.append(entry) }
    }

    /// Removes a group and keeps its terminals, now in no group, with their own colour and icon.
    public mutating func removeGroup(_ id: UUID) {
        groups.removeAll { $0.id == id }
        for index in terminals.indices where terminals[index].groupId == id { terminals[index].groupId = nil }
        terminals.removeAll { $0.isEmpty }
    }

    /// The terminals of a group, in the order of `order`.
    public func members(of groupId: UUID, in order: [UUID]) -> [UUID] {
        order.filter { self.groupId(of: $0) == groupId }
    }

    /// What can be trusted: a group once, a name, a colour and an icon that are valid, an entry only for a terminal that exists, in a group that exists.
    /// A group left with no terminal stays, it is the person's.
    public func reconciled(known: Set<UUID>) -> TerminalSidebarLayout {
        var result = TerminalSidebarLayout()
        var groupIds: Set<UUID> = []
        for var group in groups where groupIds.insert(group.id).inserted {
            group.name = Self.cleaned(group.name) ?? Copy.terminalGroupNewName()
            if ProjectColor(rawValue: group.color) == nil { group.color = Self.cycleColor(result.groups.count).rawValue }
            group.icon = group.icon?.sanitised
            result.groups.append(group)
        }
        var seen: Set<UUID> = []
        for var entry in terminals where known.contains(entry.id) && seen.insert(entry.id).inserted {
            if let groupId = entry.groupId, groupIds.contains(groupId) == false { entry.groupId = nil }
            if let color = entry.color, ProjectColor(rawValue: color) == nil { entry.color = nil }
            entry.icon = entry.icon?.sanitised
            if entry.isEmpty == false { result.terminals.append(entry) }
        }
        return result
    }

    private static func cycleColor(_ index: Int) -> ProjectColor { ProjectColor.allCases[index % ProjectColor.allCases.count] }
}

/// One block of the Terminal list: the terminals that are in no group (`group` nil) or one group with its terminals.
public struct TerminalSidebarSection: Identifiable, Equatable, Sendable {
    public let group: TerminalGroup?
    public let terminals: [StandaloneTerminalSummary]
    public var id: UUID? { group?.id }
    public var count: Int { terminals.count }
}

/// The sections of the Terminal list, the one order the sidebar, the Terminal home and the menu bar read: the terminals in no group, then each group
/// in its order. A search leaves out the groups with nothing to show; otherwise an empty group stays.
public func terminalSidebarSections(
    terminals: [StandaloneTerminalSummary], layout: TerminalSidebarLayout, searching: Bool = false
) -> [TerminalSidebarSection] {
    let groupOf = Dictionary(uniqueKeysWithValues: terminals.compactMap { terminal in layout.groupId(of: terminal.id).map { (terminal.id, $0) } })
    var sections: [TerminalSidebarSection] = []
    let loose = terminals.filter { groupOf[$0.id] == nil }
    if loose.isEmpty == false { sections.append(TerminalSidebarSection(group: nil, terminals: loose)) }
    for group in layout.groups {
        let members = terminals.filter { groupOf[$0.id] == group.id }
        if searching && members.isEmpty { continue }
        sections.append(TerminalSidebarSection(group: group, terminals: members))
    }
    return sections
}

public extension [TerminalSidebarSection] {
    /// Every terminal in the order of the sections; a folded group only hides its rows, it does not take its terminals out of the order.
    var displayedTerminals: [StandaloneTerminalSummary] { flatMap(\.terminals) }
}

/// The terminal to select once `closed` is gone: the one after it in the order the list showed, else the one before it, else none.
public func terminalAfterClosing(_ closed: UUID, in order: [UUID], remaining: Set<UUID>) -> UUID? {
    guard let index = order.firstIndex(of: closed) else { return order.first { remaining.contains($0) } }
    return order[(index + 1)...].first { remaining.contains($0) } ?? order[..<index].last { remaining.contains($0) }
}

// MARK: menus

public enum TerminalMenuAction: Equatable, Sendable {
    case open, newTab, close, markUnread
    case moveToGroup(UUID), moveToNewGroup, removeFromGroup
    case renameGroup, toggleFold, ungroup, closeGroup
    case changeIcon
}

/// A line of a terminal's or a group's context menu, built the way `SessionMenuItem` is: the title, the icon, what it does and, where it cannot
/// be used now, why.
public struct TerminalMenuItem: Equatable, Sendable {
    public let title: String
    public let icon: AppIcon
    public let action: TerminalMenuAction?
    public var children: [TerminalMenuItem] = []
    public var destructive = false
    /// Why the item cannot be used now, in words for its tooltip; nil while it can.
    public var disabledReason: String?

    init(_ title: String, _ icon: AppIcon, _ action: TerminalMenuAction?, children: [TerminalMenuItem] = [], destructive: Bool = false, disabledReason: String? = nil) {
        (self.title, self.icon, self.action, self.children, self.destructive, self.disabledReason) = (title, icon, action, children, destructive, disabledReason)
    }
}

/// The context menu of a terminal as sections the view separates with a divider: Open and New Tab; Change Icon…, Move to Group (the other groups,
/// then New Group…) and, in a group, Remove from Group; Mark as Unread (`marksUnread`: every terminal but the open one); Close.
public func terminalMenu(
    terminal: UUID, layout: TerminalSidebarLayout, marksUnread: Bool = false, bundle: Bundle? = nil, locale: Locale = .current
) -> [[TerminalMenuItem]] {
    let current = layout.groupId(of: terminal)
    let move = layout.groups.filter { $0.id != current }.map { TerminalMenuItem($0.name, .stack, .moveToGroup($0.id)) }
        + [TerminalMenuItem(Copy.terminalGroupNewMenu(bundle: bundle, locale: locale), .folderPlus, .moveToNewGroup)]
    var organise = [
        TerminalMenuItem(Copy.terminalChangeIcon(bundle: bundle, locale: locale), .photo, .changeIcon),
        TerminalMenuItem(Copy.terminalMoveToGroup(bundle: bundle, locale: locale), .stack, nil, children: move),
    ]
    if current != nil { organise.append(TerminalMenuItem(Copy.terminalRemoveFromGroup(bundle: bundle, locale: locale), .undo, .removeFromGroup)) }
    var sections = [
        [
            TerminalMenuItem(Copy.terminalOpen(bundle: bundle, locale: locale), .terminal, .open),
            TerminalMenuItem(Copy.terminalNewTab(bundle: bundle, locale: locale), .copyPlus, .newTab),
        ],
        organise,
    ]
    if marksUnread { sections.append([TerminalMenuItem(Copy.terminalMenuMarkUnread(bundle: bundle, locale: locale), .circleFilled, .markUnread)]) }
    sections.append([TerminalMenuItem(Copy.terminalClose(bundle: bundle, locale: locale), .close, .close, destructive: true)])
    return sections
}

/// The context menu of a group's header: Rename, Change Icon… and Collapse or Expand; Ungroup (off while the group is empty, with the reason); and Close Group
/// with the number of terminals it closes, or Delete Group when there are none.
public func terminalGroupMenu(
    group: TerminalGroup, count: Int, bundle: Bundle? = nil, locale: Locale = .current
) -> [[TerminalMenuItem]] {
    [
        [
            TerminalMenuItem(Copy.terminalGroupRename(bundle: bundle, locale: locale), .pencil, .renameGroup),
            TerminalMenuItem(Copy.terminalChangeIcon(bundle: bundle, locale: locale), .photo, .changeIcon),
            TerminalMenuItem(
                group.collapsed ? Copy.terminalGroupExpand(bundle: bundle, locale: locale) : Copy.terminalGroupCollapse(bundle: bundle, locale: locale),
                group.collapsed ? .chevronDown : .chevronUp, .toggleFold),
        ],
        [TerminalMenuItem(
            Copy.terminalGroupUngroup(bundle: bundle, locale: locale), .undo, .ungroup,
            disabledReason: count == 0 ? Copy.terminalGroupUngroupEmpty(bundle: bundle, locale: locale) : nil)],
        [TerminalMenuItem(Copy.terminalGroupClose(count: count, bundle: bundle, locale: locale), .close, .closeGroup, destructive: true)],
    ]
}

/// The one question Close Group asks, which says how many terminals it closes; it is worded for terminals, not for sessions.
public func terminalGroupCloseQuestion(name: String, count: Int, bundle: Bundle? = nil, locale: Locale = .current) -> Question {
    Question(
        title: Copy.terminalGroupCloseTitle(count: count, name: name, bundle: bundle, locale: locale),
        message: Copy.terminalGroupCloseMessage(bundle: bundle, locale: locale),
        confirm: Copy.terminalGroupCloseConfirm(bundle: bundle, locale: locale))
}
