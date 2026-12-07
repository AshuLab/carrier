import CarrierCore
import CarrierUI
import SwiftUI

/// What to show by status, by agent and, with more than one host, by host; nothing ticked in a kind shows everything of it. The Sessions home's also carries the sort (`sort`); the sidebar's has
/// none, since the sort has its own menu there. Both edit the same `SessionFilter`, which the window holds (docs/adr/server/0078).
struct SessionFilterPopover: View {
    /// The sort to choose from, and the sorts offered: the Sessions home only.
    var sort: Binding<SessionSort>?
    var sorts: [SessionSort] = []
    @Binding var filter: SessionFilter
    let agents: [String]
    /// The hosts to choose from; the section is drawn only with more than one.
    let hosts: [HostLabel]
    @Environment(\.pieceTheme) private var theme

    private func ticked<Value: Hashable>(_ set: WritableKeyPath<SessionFilter, Set<Value>>, _ value: Value) -> Binding<Bool> {
        Binding(
            get: { filter[keyPath: set].contains(value) },
            set: { on in
                if on { filter[keyPath: set].insert(value) } else { filter[keyPath: set].remove(value) }
            })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s4) {
            if let sort {
                heading(Copy.sessionsSortBy())
                ForEach(sorts, id: \.self) { option in
                    Button { sort.wrappedValue = option } label: {
                        HStack {
                            Text(option.title)
                            Spacer(minLength: 0)
                            if sort.wrappedValue == option { Glyph(.check) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(sort.wrappedValue == option ? .isSelected : [])
                }
                Divider().padding(.vertical, Tokens.Space.s4)
            }
            heading(Copy.sessionsFilterShow())
            ForEach(SessionFilter.offeredStatuses, id: \.self) { Toggle($0.title(), isOn: ticked(\.statuses, $0)) }
            if agents.isEmpty == false {
                Divider().padding(.vertical, Tokens.Space.s4)
                heading(Copy.sessionsFilterAgent())
                ForEach(agents, id: \.self) { Toggle($0, isOn: ticked(\.agents, $0)) }
            }
            if hosts.count > 1 {
                Divider().padding(.vertical, Tokens.Space.s4)
                heading(Copy.sessionsFilterHost())
                ForEach(hosts) { host in
                    Toggle(isOn: ticked(\.hosts, host.id)) {
                        HStack(spacing: Tokens.Space.s6) {
                            hostIconImage(host.icon, side: 13, theme: theme).foregroundStyle(.secondary).accessibilityHidden(true)
                            Text(host.name).lineLimit(1)
                            Spacer(minLength: Tokens.Space.s4)
                            if let note = host.filterNote() { Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                        }
                    }
                }
            }
            if filter.count > 0 {
                Divider().padding(.vertical, Tokens.Space.s4)
                Button(Copy.sessionsClearFilters()) { filter = SessionFilter() }.buttonStyle(.plain).foregroundStyle(.secondary)
            }
        }
        .padding(Tokens.Space.s12)
        .frame(width: 240)
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
    }
}

/// The filters that are on, one chip each that removes it, and Clear filters.
struct SessionFilterChips: View {
    let filter: SessionFilter
    let hosts: [HostLabel]
    let remove: (SessionChip) -> Void
    let clear: () -> Void

    var body: some View {
        FlowLayout(spacing: Tokens.Space.s6) {
            ForEach(filter.chips(hosts: hosts), id: \.self) { chip in
                Button { remove(chip) } label: {
                    HStack(spacing: Tokens.Space.s4) {
                        Text(chip.title())
                        Glyph(.close, size: 8)
                    }
                    .font(.caption.weight(.medium)).foregroundStyle(.white)
                    .padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s3).background(Capsule().fill(.tint))
                }
                .buttonStyle(.plain).accessibilityLabel(Copy.sessionsRemoveFilter(name: chip.title()))
            }
            Button(Copy.sessionsClearFilters(), action: clear).buttonStyle(.plain).font(.caption).foregroundStyle(.secondary)
        }
    }
}

extension SessionSort {
    var title: String {
        switch self {
        case .host: Copy.sessionSortHost()
        case .workspace: Copy.sessionSortWorkspace()
        case .age: Copy.sessionSortAge()
        case .status: Copy.sessionSortStatus()
        }
    }

    var menuTitle: String {
        switch self {
        case .host: Copy.sessionSortByHost()
        case .workspace: Copy.sessionSortByWorkspace()
        case .age: Copy.sessionSortByAge()
        case .status: Copy.sessionSortByState()
        }
    }
}
