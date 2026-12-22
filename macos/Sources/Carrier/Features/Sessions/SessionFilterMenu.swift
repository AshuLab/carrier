import CarrierCore
import CarrierUI
import SwiftUI

/// The one menu of sort and filter, the sidebar's and the Sessions home's: the sort with a check, then what to show by status, by agent and, with more than one host, by host, each a
/// submenu of ticks with how many sessions each has. Nothing ticked in a kind shows everything of it. Both edit the same `SessionFilter`, which the window holds (docs/adr/server/0078).
/// A native menu closes on every choice, so what is on is read from the chips (`SessionFilterChips`). The counts leave out the `hidden` hosts, which the sidebar does not list.
@MainActor func sessionViewMenu(
    sort: Binding<SessionSort>, filter: Binding<SessionFilter>, rows: [SessionRow], hosts: [HostLabel], hidden: Set<String> = [], theme: PieceTheme
) -> [[NativeMenuItem]] {
    // with one host there is nothing to hide, as `sidebarSessions` has it
    let listed = rows.filter { $0.listed && (hosts.count < 2 || hidden.contains($0.host) == false) }

    /// A submenu of ticks; its line carries how many are on.
    func ticks<Value: Hashable>(
        _ title: String, icon: AppIcon, _ set: WritableKeyPath<SessionFilter, Set<Value>>, of value: (SessionRow) -> Value,
        _ options: [(value: Value, title: String, image: NativeMenuItem.Image)]
    ) -> NativeMenuItem {
        let on = filter.wrappedValue[keyPath: set]
        let lines = options.map { option in
            NativeMenuItem(
                title: option.title, image: option.image, action: { filter.wrappedValue[keyPath: set].formSymmetricDifference([option.value]) },
                checked: on.contains(option.value), count: listed.count { value($0) == option.value })
        }
        return NativeMenuItem(title: title, image: menuIcon(icon, theme: theme), children: lines, count: on.isEmpty ? nil : on.count)
    }

    let order = [NativeMenuItem(title: Copy.sessionsSortBy(), header: true)]
        + offeredSessionSorts(hostCount: hosts.count).map { option in
            NativeMenuItem(title: option.title, image: menuIcon(sortIcon(option), theme: theme), action: { sort.wrappedValue = option }, checked: sort.wrappedValue == option)
        }
    var kinds = [
        NativeMenuItem(title: Copy.sessionsFilter(), header: true),
        ticks(Copy.sessionsFilterShow(), icon: .eye, \.statuses, of: \.status, SessionFilter.offeredStatuses.map { ($0, $0.title(), statusImage($0, theme: theme)) }),
    ]
    let agents = Set(rows.map(\.agent)).sorted()
    if agents.isEmpty == false {
        kinds.append(ticks(Copy.sessionsFilterAgent(), icon: .user, \.agents, of: \.agent, agents.map { agent in
            (agent, agent, .picture(agentMenuImage(agent, host: rows.first { $0.agent == agent }?.host ?? ServerChoice.thisMacID)))
        }))
    }
    if hosts.count > 1 {
        kinds.append(ticks(Copy.sessionsFilterHost(), icon: .server, \.hosts, of: \.host, hosts.map { host in
            // why a host is out of reach is said beside its name
            (host.id, [host.name, host.filterNote()].compactMap { $0 }.joined(separator: " · "), .picture(template(hostMenuIcon(host.icon, side: 14, theme: theme))))
        }))
    }
    var sections = [order, kinds]
    if filter.wrappedValue.count > 0 {
        sections.append([NativeMenuItem(title: Copy.sessionsClearFilters(), image: menuIcon(.close, theme: theme), action: { filter.wrappedValue = SessionFilter() })])
    }
    return sections
}

private func sortIcon(_ sort: SessionSort) -> AppIcon {
    switch sort {
    case .host: .server
    case .workspace: .folder
    case .age: .clock
    case .status: .activity
    }
}

/// An icon of the app's set for a menu line, in the label's color: this menu draws the app's icons and not the system's.
@MainActor private func menuIcon(_ icon: AppIcon, theme: PieceTheme) -> NativeMenuItem.Image {
    let side: CGFloat = 14
    let image = IconImages.inline(icon, side: side, set: theme.iconSet, weight: theme.iconWeight)
    return .picture(template(image.tinted(.labelColor, size: NSSize(width: side, height: side))))
}

/// The state's mark, in the colors the menu bar's menu gives it.
@MainActor private func statusImage(_ status: SessionStatus, theme: PieceTheme) -> NativeMenuItem.Image {
    switch status {
    case .needsYou: .dot(.systemOrange)
    case .unread: .dot(.systemGreen)
    case .working: .dot(.systemPurple)
    case .idle: menuIcon(.circle, theme: theme)
    case .asleep: menuIcon(.sleep, theme: theme)
    }
}

/// An image with no color of its own as a template, so the menu draws it white on the highlighted line.
private func template(_ image: NSImage) -> NSImage {
    image.isTemplate = true
    return image
}

/// An account's mark as a menu takes it: what `AccountMark` draws, in its color or the label's. Built from the parts, since a mark rendered from the view comes out on an
/// opaque ground, which tinted is a solid square.
@MainActor func agentMenuImage(_ agent: String, host: String) -> NSImage {
    let look = ProviderIdentityStore.shared.markLook(of: agent, icon: nil, host: host)
    let image = drawnMark(look)
    return look.color == nil ? template(image) : image
}

@MainActor private func drawnMark(_ look: AccountMarkLook) -> NSImage {
    let color = look.color.map { NSColor($0.color) } ?? .labelColor
    let size = NSSize(width: 14, height: 14)
    if let symbol = look.symbol, let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) {
        return image.withSymbolConfiguration(.init(paletteColors: [color])) ?? image
    }
    if look.initials.isEmpty, let mark = ProviderMark.image(look.tool) {
        // centred on its drawing as `ProviderMark` does (Codex's sits high and left in its box); y grows upward here
        let tinted = mark.tinted(color, size: size), center = ProviderMark.inkCenter(look.tool)
        return NSImage(size: size, flipped: false) { rect in
            tinted.draw(in: rect.offsetBy(dx: (0.5 - center.x) * size.width, dy: (center.y - 0.5) * size.height))
            return true
        }
    }
    let letter = look.initials.isEmpty ? String(look.tool.prefix(1)).uppercased() : look.initials
    return NSImage(size: size, flipped: false) { rect in
        let words = NSAttributedString(string: letter, attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .bold), .foregroundColor: color])
        let drawn = words.size()
        words.draw(at: NSPoint(x: rect.midX - drawn.width / 2, y: rect.midY - drawn.height / 2))
        return true
    }
}

/// The filters that are on, one quiet chip each that removes it, and a × at the end that clears them all.
struct SessionFilterChips: View {
    let filter: SessionFilter
    let hosts: [HostLabel]
    let remove: (SessionChip) -> Void
    let clear: () -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: Tokens.Space.s6) {
            FlowLayout(spacing: Tokens.Space.s6) {
                ForEach(filter.chips(hosts: hosts), id: \.self) { chip in
                    Button { remove(chip) } label: { Badge(chip.title(), trailingIcon: .close, style: .subtle) }
                        .buttonStyle(.plain).accessibilityLabel(Copy.sessionsRemoveFilter(name: chip.title()))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            IconButton(icon: .close, name: Copy.sessionsClearFilters(), size: .mini, action: clear)
        }
    }
}
