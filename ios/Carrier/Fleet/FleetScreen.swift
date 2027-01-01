import CarrierCore
import CarrierUI
import SwiftUI

/// The Fleet tab: the epics of every host the person added, in one list (`FleetList`), with what is wrong said above them.
struct FleetScreen: View {
    let servers: PhoneServers
    let list: SessionsList
    @Binding var path: NavigationPath
    /// What the side menu opens over the list.
    let pages: MenuPages
    /// The host whose epics the list keeps; the shell's, so a host's page can choose it.
    @Binding var only: String?
    /// Set when the list is the sidebar of a wide screen: an epic opens beside it and not over it.
    var openBeside: ((EpicRef) -> Void)?
    @State private var showsFinished = false
    @State private var showsHosts = false
    /// What was done or could not be, for the toast.
    @State private var told: String?

    var body: some View {
        NavigationStack(path: $path) {
            // the ages in the rows count by the minute
            TimelineView(.everyMinute) { screen(servers.fleet.list(only: only, now: $0.date)) }
                .modifier(pages)
                .chatDestinations(servers: servers, list: list)
                .epicDestinations(servers: servers, path: $path)
        }
        .opensChats($path)
        .task { if sidebar == false { await openFixtureEpic() } }
    }

    /// Fixture mode only: the epic `--fixture-epic` names, once its host said it has it.
    private func openFixtureEpic() async {
        guard servers.fixtureMode, path.isEmpty, let issue = servers.script.epic else { return }
        func find() -> EpicRef? { servers.fleet.list().groups.flatMap(\.rows).first { $0.epic.issue == issue }?.epic }
        while find() == nil, Task.isCancelled == false { try? await Task.sleep(for: .milliseconds(100)) }
        guard let epic = find() else { return }
        path.append(epic)
        guard servers.script.epicAgent, let host = servers.fleet.host(epic.host) else { return }
        while host.epics.data[epic]?.sessions == nil, Task.isCancelled == false { try? await Task.sleep(for: .milliseconds(100)) }
        if let agent = host.epics.data[epic]?.sessions?.sessions.first { path.append(EpicAgentRoute(epic: epic, agent: agent.executionId)) }
    }

    private var sidebar: Bool { openBeside != nil }

    private func open(_ epic: EpicRef) {
        if let openBeside { openBeside(epic) } else { path.append(epic) }
    }

    private func isOpen(_ row: FleetRow) -> Bool { servers.fleet.viewing.map { "\($0.repo)#\($0.issue)".lowercased() == row.id.lowercased() } ?? false }

    private func screen(_ fleet: FleetList) -> some View {
        ThemedList {
            ForEach(fleet.notices) { notice in
                Section { HostFleetNoticeView(notice: notice, resume: { resume(notice.host) }) }
            }
            if fleet.connecting.isEmpty == false, fleet.page != .reading {
                Section { Text(Copy.phoneFleetConnecting(names: fleet.connecting.formatted())).scaledFont(13).foregroundStyle(.secondary) }.listRowBackground(Color.clear)
            }
            page(fleet)
            ForEach(fleet.groups) { group in
                if group.section == .finished {
                    Section {
                        if showsFinished { rows(group) }
                    } header: {
                        FoldingHeader(title: group.section.title(), count: group.rows.count, open: $showsFinished)
                    }
                } else {
                    Section { rows(group) } header: { CountHeader(title: group.section.title(), count: group.rows.count) }
                }
            }
        }
        .sessionsListStyle(sidebar: sidebar)
        .listSectionSpacing(Tokens.Space.s12)
        .smoothly(value: fleet.groups)
        .connectionCapsuleAbove(servers)
        .modifier(FleetTitle(subtitle: only.flatMap { id in fleet.filterable.first { $0.id == id } }.map { Copy.phoneFilterOnly(what: $0.name) }, sidebar: sidebar))
        .toolbar {
            if servers.fleet.rows.isEmpty == false {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showsHosts = true } label: { Glyph(.server, size: 18) }.accessibilityLabel(Copy.phoneFleetHosts())
                }
            }
            if fleet.filterable.isEmpty == false { ToolbarItem(placement: .topBarTrailing) { FleetFilterMenu(only: $only, hosts: fleet.filterable) } }
        }
        .sheet(isPresented: $showsHosts) { FleetHostsSheet(fleet: servers.fleet).themed() }
        .refreshable { await checkNow() }
        .failureToast($told)
        // the host the filter keeps went away
        .onChange(of: fleet.filterable) { if let only, fleet.filterable.contains(where: { $0.id == only }) == false { self.only = nil } }
    }

    private func rows(_ group: FleetList.Group) -> some View {
        ForEach(group.rows) { row in FleetRowView(row: row) { open(row.epic) }.sidebarRow(sidebar, open: sidebar && isOpen(row)) }
    }

    @ViewBuilder private func page(_ fleet: FleetList) -> some View {
        switch fleet.page {
        case .list: EmptyView()
        case .reading:
            Section { ForEach(0..<3, id: \.self) { SkeletonRow(variant: $0) }.accessibilityLabel(Copy.phoneServerChecking()) }
        case .idle:
            whole(
                EmptyStateView(
                    icon: .check, title: Copy.emptyNothingNeedsYouTitle(), line: Copy.phoneFleetIdleLine(), action: (Copy.watchingCheckNow(), { Task { await checkNow() } }), actionIcon: .refresh,
                    size: .medium))
        case .none: whole(EmptyStateView(icon: .send, title: Copy.phoneFleetNoneTitle(), line: Copy.phoneFleetNoneLine(), size: .medium))
        case .away:
            whole(
                EmptyStateView(
                    icon: .cloudOff, title: Copy.phoneNoServerAnswersTitle(count: servers.fleet.hosts.count), line: Copy.phoneNoServerAnswersLine(),
                    action: (Copy.phoneTryAgain(), { servers.fleet.hosts.forEach { host in Task { await host.connection.check() } } }), actionIcon: .refresh, size: .medium))
        case .filteredOut: whole(EmptyStateView(icon: .search, title: Copy.phoneFleetNoneHere(), line: Copy.phoneFleetNoneHereLine(), size: .medium))
        }
    }

    private func whole(_ page: EmptyStateView) -> some View { Section { page.frame(maxWidth: .infinity) }.listRowBackground(Color.clear) }

    private func resume(_ id: String) {
        guard let host = servers.fleet.host(id) else { return }
        Task { if let said = await host.send(.resume) { told = said } }
    }

    private func checkNow() async {
        guard servers.fleet.hosts.contains(where: { $0.value.mode == .running }) else { return }
        let missed = await servers.fleet.checkNow()
        told = missed.isEmpty ? Copy.phoneFleetChecked() : missed.joined(separator: " ")
    }
}

/// The title with what the filter keeps under it, large on a phone and at the sidebar's size beside an epic.
private struct FleetTitle: ViewModifier {
    let subtitle: String?
    let sidebar: Bool

    func body(content: Content) -> some View {
        if sidebar {
            content.screenTitle(Copy.fleetName(), size: 24).safeAreaInset(edge: .top, spacing: 0) {
                if let subtitle {
                    Text(subtitle).scaledFont(13).foregroundStyle(.secondary).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Tokens.Space.s20).padding(.bottom, Tokens.Space.s4)
                }
            }
        } else {
            content.projectsTitle(Copy.fleetName(), subtitle: subtitle)
        }
    }
}

/// An epic: its state, its title, its repository and number with the host that took it, and where it stands; in Your turn, with what to do.
struct FleetRowView: View {
    let row: FleetRow
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: open) {
            HStack(alignment: .top, spacing: Tokens.Space.s12) {
                StateGlyph(state: row.state, attention: row.attention).dynamicTypeSize(...DynamicTypeSize.xxLarge)
                let line = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Space.s8)) : AnyLayout(HStackLayout(alignment: .center, spacing: Tokens.Space.s8))
                line {
                    VStack(alignment: .leading, spacing: Tokens.Space.s3) {
                        Text(row.title).scaledFont(15, weight: .medium).lineLimit(typeSize.isAccessibilitySize ? 4 : 2).multilineTextAlignment(.leading)
                        let place = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Space.s4)) : AnyLayout(HStackLayout(spacing: Tokens.Space.s6))
                        place {
                            Text(row.place).lineLimit(1).layoutPriority(1)
                            if let host = row.host { HostPill(icon: HostGlyph(icon: host.icon, size: 10), name: host.name, answering: host.notAnswering == false) }
                        }
                        .scaledFont(12).foregroundStyle(.secondary)
                        Text(row.line).scaledFont(12).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading)
                    }
                    if typeSize.isAccessibilitySize == false { Spacer(minLength: Tokens.Space.s4) }
                    if let action = row.action {
                        Text(action).scaledFont(13, weight: .semibold).foregroundStyle(Color.accentColor).padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s6)
                            .background(Capsule().fill(Color.accentColor.opacity(0.14))).fixedSize()
                    }
                }
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            }
            .padding(.vertical, Tokens.Space.s2)
            .opacity(row.dimmed ? 0.7 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([row.title, row.place, row.host.map { Copy.sessionOnHost(name: $0.name) }, row.line].compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint(row.action ?? "")
        .accessibilityAddTraits(.isButton)
    }
}

private struct HostFleetNoticeView: View {
    let notice: HostFleetNotice
    let resume: () -> Void

    var body: some View {
        AlertView(variant, icon: icon, title: notice.title, line: notice.line, action: notice.kind == .paused ? (Copy.lifecycleIntakeResume(), resume) : nil).plain()
    }

    private var variant: AlertVariant {
        switch notice.kind {
        case .paused, .stopping, .stopped: .neutral
        case .problem, .repos, .old, .unreadable: .warning
        }
    }

    private var icon: AppIcon? {
        switch notice.kind {
        case .paused: .pause
        case .stopping, .stopped: .power
        case .problem, .repos, .old, .unreadable: nil
        }
    }
}

/// A group's header that shows and hides its rows.
private struct FoldingHeader: View {
    let title: String
    let count: Int
    @Binding var open: Bool

    var body: some View {
        Button { withSmooth { open.toggle() } } label: {
            HStack(spacing: Tokens.Space.s6) {
                Text(title)
                Glyph(.chevronRight, size: 10).rotationEffect(.degrees(open ? 90 : 0)).accessibilityHidden(true)
                Spacer()
                Text("\(count)").monospacedDigit()
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .scaledFont(12, weight: .semibold).foregroundStyle(.secondary).textCase(nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits([.isHeader, .isButton])
        .accessibilityValue(open ? Copy.pieceExpanded() : Copy.pieceCollapsed())
    }
}

/// Which host's epics to keep; the queue stays, since nobody has taken it.
private struct FleetFilterMenu: View {
    @Binding var only: String?
    let hosts: [HostLabel]

    var body: some View {
        Menu {
            Picker(Copy.phoneFilterServer(), selection: $only) {
                Text(Copy.phoneFleetAllHosts()).tag(String?.none)
                ForEach(hosts) { Text($0.name).tag(String?.some($0.id)) }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: only == nil ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
        }
        .accessibilityLabel(Copy.sessionsFilter())
        .accessibilityValue(hosts.first { $0.id == only }?.name ?? "")
    }
}

extension View {
    /// A toast at the foot with what could not be done, which leaves by itself.
    func failureToast(_ words: Binding<String?>) -> some View { modifier(FailureToast(words: words)) }
}

private struct FailureToast: ViewModifier {
    @Binding var words: String?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) { if let words { Toast(words).padding(.bottom, Tokens.Space.s16).transition(.opacity) } }
            .task(id: words) {
                guard let words else { return }
                AccessibilityNotification.Announcement(words).post()
                try? await Task.sleep(for: .seconds(max(4, Double(words.count) / 15)))
                if Task.isCancelled == false { self.words = nil }
            }
    }
}
