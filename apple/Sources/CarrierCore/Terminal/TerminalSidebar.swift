import Foundation

/// A named, coloured and collapsible header of the Terminal list that collects standalone terminals. It owns no terminal and no folder, and it is flat.
public struct TerminalGroup: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public var name: String
    /// A `ProjectColor` name, checked on read.
    public var color: String
    public var collapsed: Bool
    /// A pinned group is listed under `Pinned` and not again among the rest.
    public var pinned = false
    /// nil is Auto: the colour square.
    public var icon: TerminalIconChoice?

    public var projectColor: ProjectColor { ProjectColor(rawValue: color) ?? .blue }
}

/// What the sidebar keeps about one terminal, by the owner id of `.terminal(id)`: its group, the name the person gave it and whether it is pinned.
/// An entry that keeps none of the three is not kept.
public struct TerminalSidebarEntry: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public var groupId: UUID?
    /// nil is the default name, the one the shell sets.
    public var name: String?
    public var pinned = false
    /// A `ProjectColor` name of a loose terminal, checked on read; a terminal in a group wears its group's.
    public var color: String?
    /// nil is Auto: the process icon.
    public var icon: TerminalIconChoice?

    /// An entry that says nothing is not kept.
    var isEmpty: Bool { groupId == nil && name == nil && pinned == false && color == nil && icon == nil }
}

// A file written before a key existed still reads: the missing keys are the defaults.
extension TerminalGroup {
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try values.decode(UUID.self, forKey: .id), name: try values.decode(String.self, forKey: .name),
            color: try values.decode(String.self, forKey: .color), collapsed: try values.decode(Bool.self, forKey: .collapsed),
            pinned: try values.decodeIfPresent(Bool.self, forKey: .pinned) ?? false,
            icon: try values.decodeIfPresent(TerminalIconChoice.self, forKey: .icon))
    }
}

extension TerminalSidebarLayout {
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        schemaVersion = try values.decode(Int.self, forKey: .schemaVersion)
        groups = try values.decode([TerminalGroup].self, forKey: .groups)
        terminals = try values.decode([TerminalSidebarEntry].self, forKey: .terminals)
        templates = try values.decodeIfPresent([TerminalGroupTemplate].self, forKey: .templates) ?? []
    }
}

extension TerminalSidebarEntry {
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try values.decode(UUID.self, forKey: .id), groupId: try values.decodeIfPresent(UUID.self, forKey: .groupId),
            name: try values.decodeIfPresent(String.self, forKey: .name), pinned: try values.decodeIfPresent(Bool.self, forKey: .pinned) ?? false,
            color: try values.decodeIfPresent(String.self, forKey: .color), icon: try values.decodeIfPresent(TerminalIconChoice.self, forKey: .icon))
    }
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
    /// The templates saved from groups, in the order they were saved (`TerminalTemplates.swift`).
    public var templates: [TerminalGroupTemplate] = []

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
        Set((groups.compactMap(\.icon) + terminals.compactMap(\.icon) + templates.compactMap(\.icon)).compactMap { icon in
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

    /// Puts a terminal in a group, at `index` among the group's terminals (the end when nil), or takes it out with `nil`; a group that does not exist
    /// leaves the terminal where it was. Its name and pin go with it.
    public mutating func move(_ terminal: UUID, toGroup groupId: UUID?, at index: Int? = nil) {
        if let groupId, groups.contains(where: { $0.id == groupId }) == false { return }
        var entry = terminals.first { $0.id == terminal } ?? TerminalSidebarEntry(id: terminal)
        terminals.removeAll { $0.id == terminal }
        entry.groupId = groupId
        guard entry.isEmpty == false else { return }
        let members = terminals.indices.filter { terminals[$0].groupId == groupId }
        if groupId != nil, let index, index < members.count {
            terminals.insert(entry, at: members[max(index, 0)])
        } else {
            terminals.append(entry)
        }
    }

    /// Lists `copy` as another terminal like `source`: right after it in its group, with its name, colour and icon and not its pin.
    /// A terminal the layout keeps nothing about has nothing to copy.
    public mutating func duplicate(_ source: UUID, as copy: UUID) {
        guard let index = terminals.firstIndex(where: { $0.id == source }), terminals.contains(where: { $0.id == copy }) == false else { return }
        let kept = terminals[index]
        let entry = TerminalSidebarEntry(id: copy, groupId: kept.groupId, name: kept.name, pinned: false, color: kept.color, icon: kept.icon)
        if entry.isEmpty == false { terminals.insert(entry, at: index + 1) }
    }

    /// Puts a group before `other`, or last when `other` is nil; a group that does not exist changes nothing.
    public mutating func moveGroup(_ id: UUID, before other: UUID?) {
        guard let from = groups.firstIndex(where: { $0.id == id }), id != other else { return }
        let group = groups.remove(at: from)
        groups.insert(group, at: other.flatMap { target in groups.firstIndex { $0.id == target } } ?? groups.endIndex)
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

    /// Removes a group and keeps its terminals, now in no group, with their own colour and icon.
    public mutating func removeGroup(_ id: UUID) {
        groups.removeAll { $0.id == id }
        for index in terminals.indices where terminals[index].groupId == id { terminals[index].groupId = nil }
        terminals.removeAll(where: \.isEmpty)
    }

    /// The name the person gave a terminal; nil while it has the default.
    public func name(of terminal: UUID) -> String? { terminals.first { $0.id == terminal }?.name }

    public func isPinned(_ terminal: UUID) -> Bool { terminals.first { $0.id == terminal }?.pinned == true }

    /// Renames a terminal: trimmed and capped, and an empty name goes back to the default.
    public mutating func renameTerminal(_ terminal: UUID, to name: String) { edit(terminal) { $0.name = Self.cleaned(name) } }

    public mutating func setPinned(_ ids: [UUID], _ pinned: Bool) {
        for id in ids { edit(id) { $0.pinned = pinned } }
    }

    public mutating func setGroupPinned(_ id: UUID, _ pinned: Bool) {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return }
        groups[index].pinned = pinned
    }

    /// Changes what is kept about one terminal and forgets the entry once it keeps nothing.
    private mutating func edit(_ terminal: UUID, _ change: (inout TerminalSidebarEntry) -> Void) {
        var entry = terminals.first { $0.id == terminal } ?? TerminalSidebarEntry(id: terminal)
        change(&entry)
        if let index = terminals.firstIndex(where: { $0.id == terminal }) {
            if entry.isEmpty { terminals.remove(at: index) } else { terminals[index] = entry }
        } else if entry.isEmpty == false {
            terminals.append(entry)
        }
    }

    /// The terminals of a group, in the order the group keeps, leaving out those that are not in `known`.
    public func members(of groupId: UUID, in known: [UUID]) -> [UUID] {
        terminals.filter { $0.groupId == groupId && known.contains($0.id) }.map(\.id)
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
            entry.name = entry.name.flatMap(Self.cleaned)
            if let color = entry.color, ProjectColor(rawValue: color) == nil { entry.color = nil }
            entry.icon = entry.icon?.sanitised
            if entry.isEmpty == false { result.terminals.append(entry) }
        }
        var templateIds: Set<UUID> = []
        result.templates = templates.filter { templateIds.insert($0.id).inserted }.compactMap(\.cleaned)
        return result
    }

    private static func cycleColor(_ index: Int) -> ProjectColor { ProjectColor.allCases[index % ProjectColor.allCases.count] }
}

/// Which of the two places a terminal is drawn in: a pinned one is two rows, one under `Pinned` and one where it belongs, so a row is known by both.
public struct TerminalRowID: Hashable, Sendable {
    public let terminal: UUID
    public let place: Place
    public enum Place: Sendable { case pinned, body }
}

public struct TerminalSidebarRow: Identifiable, Equatable, Sendable {
    public let id: TerminalRowID
    public let summary: StandaloneTerminalSummary
}

/// One block of the Terminal list.
public struct TerminalSidebarSection: Identifiable, Equatable, Sendable {
    public enum Part: Equatable, Sendable {
        /// The pinned terminals, which have no header.
        case pinnedTerminals
        /// A pinned group, with its header, drawn under `Pinned` and nowhere else.
        case pinnedGroup
        /// The terminals that are in no group and not pinned.
        case loose
        case group
    }
    /// The label the list draws above a block: `Pinned` over the first pinned one and `Terminals` over the first of the rest while anything is pinned.
    public enum Label: Equatable, Sendable { case pinned, terminals }

    public let part: Part
    public let group: TerminalGroup?
    public let terminals: [StandaloneTerminalSummary]
    public var label: Label?
    public var id: String { group?.id.uuidString ?? (part == .pinnedTerminals ? "pinned" : "loose") }
    public var count: Int { terminals.count }
    public var rows: [TerminalSidebarRow] {
        terminals.map { TerminalSidebarRow(id: TerminalRowID(terminal: $0.id, place: part == .pinnedTerminals ? .pinned : .body), summary: $0) }
    }
}

/// The sections of the Terminal list, the one order the sidebar, the Terminal home and the menu bar read: under `Pinned` the pinned terminals and then the
/// pinned groups, then the terminals in no group, then each group in its order. A pinned terminal that is in a group is also listed in its group.
/// A search leaves out the groups with nothing to show; otherwise an empty group stays.
public func terminalSidebarSections(
    terminals: [StandaloneTerminalSummary], layout: TerminalSidebarLayout, searching: Bool = false
) -> [TerminalSidebarSection] {
    let groupOf = Dictionary(uniqueKeysWithValues: terminals.compactMap { terminal in layout.groupId(of: terminal.id).map { (terminal.id, $0) } })
    let byId = Dictionary(uniqueKeysWithValues: terminals.map { ($0.id, $0) })
    func blocks(of groups: [TerminalGroup], _ part: TerminalSidebarSection.Part) -> [TerminalSidebarSection] {
        groups.compactMap { group in
            let inGroup = layout.terminals.filter { $0.groupId == group.id }.compactMap { byId[$0.id] }
            return searching && inGroup.isEmpty ? nil : TerminalSidebarSection(part: part, group: group, terminals: inGroup)
        }
    }
    var sections: [TerminalSidebarSection] = []
    let pinned = terminals.filter { layout.isPinned($0.id) }
    if pinned.isEmpty == false { sections.append(TerminalSidebarSection(part: .pinnedTerminals, group: nil, terminals: pinned)) }
    sections += blocks(of: layout.groups.filter(\.pinned), .pinnedGroup)
    let pinnedBlocks = sections.count
    let loose = terminals.filter { groupOf[$0.id] == nil && layout.isPinned($0.id) == false }
    if loose.isEmpty == false { sections.append(TerminalSidebarSection(part: .loose, group: nil, terminals: loose)) }
    sections += blocks(of: layout.groups.filter { $0.pinned == false }, .group)
    if pinnedBlocks > 0 {
        sections[0].label = .pinned
        if sections.count > pinnedBlocks { sections[pinnedBlocks].label = .terminals }
    }
    return sections
}

public extension [TerminalSidebarSection] {
    /// Every terminal once, in the order of the sections; a folded group only hides its rows, it does not take its terminals out of the order.
    var displayedTerminals: [StandaloneTerminalSummary] {
        var seen: Set<UUID> = []
        return flatMap(\.terminals).filter { seen.insert($0.id).inserted }
    }

    /// The terminals whose rows are drawn, once each: a folded group draws none, unless a search is open.
    func shownTerminals(searching: Bool) -> [UUID] {
        var seen: Set<UUID> = []
        return filter { $0.group?.collapsed != true || searching }.flatMap(\.terminals).map(\.id).filter { seen.insert($0).inserted }
    }
}

/// The terminal to select once `closed` is gone: the one after it in the order the list showed, else the one before it, else none.
public func terminalAfterClosing(_ closed: UUID, in order: [UUID], remaining: Set<UUID>) -> UUID? {
    guard let index = order.firstIndex(of: closed) else { return order.first { remaining.contains($0) } }
    return order[(index + 1)...].first { remaining.contains($0) } ?? order[..<index].last { remaining.contains($0) }
}
