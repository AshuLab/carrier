import CarrierCore
import CarrierUI
import SwiftUI

/// The page of an epic: the Mac's timeline (`EpicTimelineView`) of the host that has it, what is wrong with that host over it, and GitHub's side behind a button.
struct EpicScreen: View {
    let asked: EpicRef
    let servers: PhoneServers
    @Binding var path: NavigationPath
    @State private var showsGitHub = false
    /// The page has room for GitHub's side in a column.
    @State private var roomy = false
    @State private var roles = RoleIdentities.none
    @Environment(\.openURL) private var openURL

    var body: some View {
        TimelineView(.everyMinute) { time in
            switch FleetEpic.page(asked, in: servers.fleet.hosts.map(\.value)) {
            case .epic(let epic): page(epic, now: time.date)
            case .reading: ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityLabel(Copy.phoneServerChecking())
            case .gone:
                EmptyStateView(
                    icon: .send, title: Copy.phoneFleetGoneTitle(), line: Copy.phoneFleetGoneLine(),
                    action: (Copy.phoneFleetOpenIssue(), { URL(string: "https://github.com/\(asked.repo)/issues/\(asked.issue)").map { openURL($0) } }), size: .medium
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .themedWindowBackground()
        .navigationBarTitleDisplayMode(.inline)
        .onGeometryChange(for: Bool.self) { $0.size.width >= 820 } action: { roomy = $0 }
        .onAppear { servers.fleet.viewing = asked }
    }

    private func page(_ epic: FleetEpic, now: Date) -> some View {
        let host = servers.fleet.host(epic.ref.host)
        let data = host?.epics.data[epic.ref]
        let panel = epicPanel(epic.subject, reply: data?.epic, off: epic.live == false, now: now.epochMilliseconds)
        let stop = epic.stop(host?.epics, data: data) { host?.connection.offers?.shortName(of: $0) ?? $0 }
        let answered = epic.answered(data, in: servers.fleet.answers)
        return HStack(spacing: Tokens.Space.none) {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Space.s18) {
                    VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                        EpicHeaderView(header: epic.header(data?.epic, now: now))
                        if servers.fleet.hosts.count > 1, epic.isQueued == false {
                            HostPill(icon: HostGlyph(icon: epic.host.icon, size: 10), name: epic.host.name, answering: epic.host.mode != .away).padding(.leading, TimelineNode.side + TimelineNode.gap)
                        }
                    }
                    if let notice = epic.notice(now: now) { AlertView(epic.host.mode == .away ? .warning : .neutral, icon: epic.host.mode == .away ? .cloudOff : .power, title: notice.title, line: notice.line) }
                    EpicTimelineView(subject: epic.subject, steps: epic.steps(data, roles: roles, stop: stop, answered: answered), reply: data?.epic, host: epic.ref.host, open: { path.append(EpicAgentRoute(epic: epic.ref, agent: $0)) }) { step in
                        foot(step, epic, data, stop: answered.done ? nil : stop)
                    }
                }
                .padding(Tokens.Space.s16)
                .frame(maxWidth: 720).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            if roomy {
                Divider()
                VStack(alignment: .leading, spacing: Tokens.Space.none) {
                    Text(Copy.phoneFleetOnGitHub()).scaledFont(17, weight: .semibold).accessibilityAddTraits(.isHeader).padding([.horizontal, .top], Tokens.Space.s14)
                    EpicPanelView(panel: panel)
                }
                .frame(width: 320)
            }
        }
        .navigationTitle(epic.place)
        .toolbar {
            if roomy == false {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showsGitHub = true } label: { Glyph(.gitPullRequest, size: 18) }.accessibilityLabel(Copy.phoneFleetOnGitHub())
                }
            }
        }
        .sheet(isPresented: $showsGitHub) {
            EpicGitHubSheet(panel: panel).themed()
        }
        .onChange(of: roomy) { if roomy { showsGitHub = false } }
        .modifier(EpicReading(focus: epic.focus(data, agent: nil), servers: servers))
        .task(id: epic.live ? epic.ref.host : nil) { if epic.live, let host { roles = await host.roles() } }
    }

    @ViewBuilder private func foot(_ step: TimelineStep, _ epic: FleetEpic, _ data: EpicData?, stop: FleetEpic.Stop?) -> some View {
        switch step.state {
        case .done:
            if case .review(let round) = step.kind, let card = findingsCard(data?.epic, stage: "fix", round: round) ?? findingsCard(data?.epic, stage: "review", round: round) {
                FindingsCardView(card: card, reviewer: nil)
            }
        case .stopped, .waiting:
            if let stop, let host = servers.fleet.host(epic.ref.host) { EpicStopView(step: step, epic: epic.ref, stop: stop, host: host, answers: servers.fleet.answers) }
        case .current, .toCome, .ready, .cancelled, .queued, .halfway: EmptyView()
        }
    }
}

/// GitHub's side of an epic: the pull request, its checks, its conflicts, the comments nobody resolved and the slices.
private struct EpicGitHubSheet: View {
    let panel: EpicPanel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            EpicPanelView(panel: panel)
                .themedWindowBackground()
                .navigationTitle(Copy.phoneFleetOnGitHub())
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(Copy.chatClose()) } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Reads an epic from its host while the page is on screen.
struct EpicReading: ViewModifier {
    let focus: EpicFocus
    let servers: PhoneServers
    @State private var page = UUID()
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                visible = true
                servers.fleet.host(focus.epic.host)?.show(focus, by: page)
            }
            .onChange(of: focus) { old, new in
                guard visible else { return }
                if old.epic.host != new.epic.host { servers.fleet.host(old.epic.host)?.hide(by: page) }
                servers.fleet.host(new.epic.host)?.show(new, by: page)
            }
            .onDisappear {
                visible = false
                servers.fleet.host(focus.epic.host)?.hide(by: page)
            }
    }
}

extension View {
    /// The pages of an epic, for a stack that lists them.
    /// `besideList` is for an epic that is the first screen beside the sidebar: it has no list under it to go back to.
    func epicDestinations(servers: PhoneServers, path: Binding<NavigationPath>, besideList: Bool = false) -> some View {
        navigationDestination(for: EpicRef.self) { EpicScreen(asked: $0, servers: servers, path: path).id($0).toolbarVisibility(.hidden, for: .tabBar).navigationBarBackButtonHidden(besideList) }
            .navigationDestination(for: EpicAgentRoute.self) { EpicAgentScreen(route: $0, servers: servers, path: path).toolbarVisibility(.hidden, for: .tabBar) }
    }
}
