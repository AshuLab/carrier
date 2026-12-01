import Foundation

// MARK: menus

public enum TerminalMenuAction: Equatable, Sendable {
    case open, newTab, duplicate, close, markUnread
    case moveToGroup(UUID), moveToNewGroup, removeFromGroup
    /// On a terminal's row it renames the terminal; on a tab's or a split's row, that tab or split.
    case renameTerminal, pin, unpin
    case renameGroup, toggleFold, ungroup, closeGroup
    case changeIcon
    case saveAsTemplate
    case newTerminal, newGroup, startTemplate(UUID), deleteTemplate(UUID)
}

/// A line of a terminal's or a group's context menu, built the way `SessionMenuItem` is: the title, the icon, what it does and, where it cannot
/// be used now, why.
public struct TerminalMenuItem: Equatable, Sendable {
    public let title: String
    public let icon: AppIcon
    public let action: TerminalMenuAction?
    public var children: [TerminalMenuItem] = []
    public var destructive = false
    /// The colour the item's dot wears instead of its icon: a template's.
    public var color: ProjectColor?
    /// Why the item cannot be used now, in words for its tooltip; nil while it can.
    public var disabledReason: String?

    init(
        _ title: String, _ icon: AppIcon, _ action: TerminalMenuAction?, children: [TerminalMenuItem] = [], destructive: Bool = false, color: ProjectColor? = nil,
        disabledReason: String? = nil
    ) {
        (self.title, self.icon, self.action, self.children, self.destructive, self.color, self.disabledReason) = (title, icon, action, children, destructive, color, disabledReason)
    }
}

/// The context menu of a terminal as sections the view separates with a divider: Open, New Tab and Duplicate; Rename and Pin or Unpin; Change Icon…, Move to Group
/// (the other groups, then New Group…) and, in a group, Remove from Group; Mark as Unread (`marksUnread`: every terminal but the open one); Close.
/// For a selection of several terminals (`selection`, the terminal clicked among them) only the lines that can act on all of them stay: Pin or Unpin,
/// Move to Group and Remove from Group.
public func terminalMenu(
    terminal: UUID, layout: TerminalSidebarLayout, selection: [UUID]? = nil, marksUnread: Bool = false, bundle: Bundle? = nil,
    locale: Locale = .current
) -> [[TerminalMenuItem]] {
    let chosen = selection ?? [terminal]
    let many = chosen.count > 1
    let inGroup = chosen.contains { layout.groupId(of: $0) != nil }
    let current = many ? nil : layout.groupId(of: terminal)
    let move = layout.groups.filter { $0.id != current }.map { TerminalMenuItem($0.name, .stack, .moveToGroup($0.id)) }
        + [TerminalMenuItem(Copy.terminalGroupNewMenu(bundle: bundle, locale: locale), .folderPlus, .moveToNewGroup)]
    var organise = [TerminalMenuItem(Copy.terminalMoveToGroup(bundle: bundle, locale: locale), .stack, nil, children: move)]
    if inGroup { organise.append(TerminalMenuItem(Copy.terminalRemoveFromGroup(bundle: bundle, locale: locale), .undo, .removeFromGroup)) }
    let pinned = chosen.allSatisfy(layout.isPinned)
    let pin = TerminalMenuItem(
        pinned ? Copy.terminalUnpin(bundle: bundle, locale: locale) : Copy.terminalPin(bundle: bundle, locale: locale), pinned ? .pinOff : .pin,
        pinned ? .unpin : .pin)
    if many { return [[pin], organise] }
    organise.insert(TerminalMenuItem(Copy.terminalChangeIcon(bundle: bundle, locale: locale), .photo, .changeIcon), at: 0)
    var sections = [
        [
            TerminalMenuItem(Copy.terminalOpen(bundle: bundle, locale: locale), .terminal, .open),
            TerminalMenuItem(Copy.terminalNewTab(bundle: bundle, locale: locale), .copyPlus, .newTab),
            TerminalMenuItem(Copy.terminalDuplicate(bundle: bundle, locale: locale), .copy, .duplicate),
        ],
        [TerminalMenuItem(Copy.terminalRename(bundle: bundle, locale: locale), .pencil, .renameTerminal), pin],
        organise,
    ]
    if marksUnread { sections.append([TerminalMenuItem(Copy.terminalMenuMarkUnread(bundle: bundle, locale: locale), .circleFilled, .markUnread)]) }
    sections.append([TerminalMenuItem(Copy.terminalClose(bundle: bundle, locale: locale), .close, .close, destructive: true)])
    return sections
}

/// The context menu of a tab's row: Rename Tab and Close Tab.
public func terminalTabMenu(bundle: Bundle? = nil, locale: Locale = .current) -> [[TerminalMenuItem]] {
    [
        [TerminalMenuItem(Copy.terminalRenameTab(bundle: bundle, locale: locale), .pencil, .renameTerminal)],
        [TerminalMenuItem(Copy.terminalCloseTab(bundle: bundle, locale: locale), .close, .close, destructive: true)],
    ]
}

/// The context menu of a split's row: Rename Pane, Duplicate Pane (another pane like it, beside it in its tab) and Close Pane.
public func terminalPaneMenu(bundle: Bundle? = nil, locale: Locale = .current) -> [[TerminalMenuItem]] {
    [
        [
            TerminalMenuItem(Copy.terminalRenamePane(bundle: bundle, locale: locale), .pencil, .renameTerminal),
            TerminalMenuItem(Copy.terminalDuplicatePane(bundle: bundle, locale: locale), .copy, .duplicate),
        ],
        [TerminalMenuItem(Copy.terminalClosePane(bundle: bundle, locale: locale), .close, .close, destructive: true)],
    ]
}

/// The context menu of a group's header: Rename, Change Icon…, Pin or Unpin and Collapse or Expand; Save as Template… and Ungroup (both off while the group is empty, with the reason); and Close Group
/// with the number of terminals it closes, or Delete Group when there are none.
public func terminalGroupMenu(
    group: TerminalGroup, count: Int, bundle: Bundle? = nil, locale: Locale = .current
) -> [[TerminalMenuItem]] {
    [
        [
            TerminalMenuItem(Copy.terminalGroupRename(bundle: bundle, locale: locale), .pencil, .renameGroup),
            TerminalMenuItem(Copy.terminalChangeIcon(bundle: bundle, locale: locale), .photo, .changeIcon),
            TerminalMenuItem(
                group.pinned ? Copy.terminalUnpin(bundle: bundle, locale: locale) : Copy.terminalPin(bundle: bundle, locale: locale),
                group.pinned ? .pinOff : .pin, group.pinned ? .unpin : .pin),
            TerminalMenuItem(
                group.collapsed ? Copy.terminalGroupExpand(bundle: bundle, locale: locale) : Copy.terminalGroupCollapse(bundle: bundle, locale: locale),
                group.collapsed ? .chevronDown : .chevronUp, .toggleFold),
        ],
        [
            TerminalMenuItem(
                Copy.terminalGroupSaveTemplate(bundle: bundle, locale: locale), .layoutColumns, .saveAsTemplate,
                disabledReason: count == 0 ? Copy.terminalGroupSaveTemplateEmpty(bundle: bundle, locale: locale) : nil),
            TerminalMenuItem(
                Copy.terminalGroupUngroup(bundle: bundle, locale: locale), .undo, .ungroup,
                disabledReason: count == 0 ? Copy.terminalGroupUngroupEmpty(bundle: bundle, locale: locale) : nil),
        ],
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
