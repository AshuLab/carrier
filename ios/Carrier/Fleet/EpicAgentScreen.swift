import CarrierCore
import CarrierUI
import SwiftUI

/// An agent's session of an epic, or with `slice` the work of the subagent that took that slice.
struct EpicAgentRoute: Hashable {
    let epic: EpicRef
    /// The execution id.
    let agent: String
    var slice: String?
}

/// An agent's whole session, read only: its runs oldest first, a cut before the one that answers a review. A running one opens at its end and follows it.
struct EpicAgentScreen: View {
    let route: EpicAgentRoute
    let servers: PhoneServers
    @Binding var path: NavigationPath
    @State private var flipped: Set<String> = []
    @State private var roles = RoleIdentities.none
    @AppStorage(Preference.chatShowReasoning) private var showsReasoning

    var body: some View {
        switch FleetEpic.page(route.epic, in: servers.fleet.hosts.map(\.value)) {
        case .epic(let epic): page(epic)
        case .reading, .gone: says(Copy.epicsSessionNoTranscript()).themedWindowBackground()
        }
    }

    @ViewBuilder private func page(_ epic: FleetEpic) -> some View {
        let host = servers.fleet.host(epic.ref.host)
        let data = host?.epics.data[epic.ref]
        let session = agentSession(route.agent, epic.subject, sessions: data?.sessions, reply: data?.epic, roles: roles, off: epic.live == false, now: epic.snapshot.now)
        let list = sessionList(
            data?.sessions, transcripts: data?.transcripts ?? [:], slices: data?.epic?.slices ?? [], now: epic.snapshot.now, resumable: false, open: agentRunIds(route.agent, in: data?.sessions), off: epic.live == false)
        let end: UnitPoint = session?.state == .running ? .bottom : .top
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Tokens.Space.s12) {
                if let slice = route.slice {
                    if let work = subagentWork(lane: slice, in: list, epic: epic.header(data?.epic).title) { items(work.items, "slice-\(slice)") } else { missing(epic, list) }
                } else if let session {
                    AgentIdentityLine(agent: session.agent, host: epic.ref.host)
                    ForEach(session.runs) { run in rows(run, epic, data, list) }
                } else {
                    missing(epic, list)
                }
            }
            .padding(.horizontal, Tokens.Space.s16).padding(.vertical, Tokens.Space.s12)
            .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(end, for: .initialOffset)
        .defaultScrollAnchor(end, for: .sizeChanges)
        .themedWindowBackground()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            DockNotice(icon: .lock, title: Copy.epicsSessionReadOnly(), line: nil).padding(.horizontal, Tokens.Space.s12).padding(.bottom, Tokens.Space.s6)
        }
        .navigationTitle(route.slice.flatMap { subagentWork(lane: $0, in: list, epic: "")?.header.title } ?? session?.title ?? epic.place)
        .navigationSubtitle(epic.place)
        .navigationBarTitleDisplayMode(.inline)
        .modifier(EpicReading(focus: epic.focus(data, agent: route.agent), servers: servers))
        .task(id: epic.live ? epic.ref.host : nil) { if epic.live, let host { roles = await host.roles() } }
    }

    @ViewBuilder private func rows(_ run: AgentSession.Run, _ epic: FleetEpic, _ data: EpicData?, _ list: SessionList) -> some View {
        if let cut = run.cut {
            HStack(spacing: Tokens.Space.s10) {
                VStack { Divider() }
                Text(cut).scaledFont(12, weight: .medium).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                VStack { Divider() }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
        if let section = list.sections.first(where: { $0.id == run.id }) {
            if run.answers, let card = findingsCard(data?.epic, stage: section.stage, round: section.round) { FindingsCardView(card: card, reviewer: nil) }
            transcript(section, epic)
            // round numbers restart after a requeue: only the newest session of a round shows what the round found
            if section.stage == "review", list.sections.last(where: { $0.stage == section.stage && $0.round == section.round })?.id == section.id,
                let card = findingsCard(data?.epic, stage: section.stage, round: section.round)
            {
                FindingsCardView(card: card, reviewer: nil)
            }
            if let result = section.result { ResultCardView(card: result, open: flipped.contains("result:\(section.id)")) { flipped.formSymmetricDifference(["result:\(section.id)"]) } }
            if let failure = run.failure, section.showsError == false { FailureBannerView(banner: failedTurnBanner(agent: "", error: failure), host: epic.ref.host, copyDetails: true) }
        }
    }

    @ViewBuilder private func transcript(_ section: SessionSection, _ epic: FleetEpic) -> some View {
        if section.unreadable {
            says(Copy.epicsSessionUnreadable())
        } else {
            switch section.body {
            case .loading: epic.live ? EmptyLine(Copy.chatLoading(), loading: true) : says(unread(epic))
            case .items(let found) where found.isEmpty: says(section.state == .running ? Copy.epicsWorking() : Copy.epicsSessionNoTranscript())
            case .items(let found): items(found, section.id)
            case .tail(let lines): MonoLines(lines: lines.isEmpty ? [Copy.chatLogNoOutput()] : lines, monospace: MonospaceStyle.shared.settings).codeFont(12).foregroundStyle(.secondary)
            }
        }
    }

    private func items(_ found: [FlowItem], _ key: String) -> some View {
        ForEach(visibleFlow(found, mode: .collapsed, showsReasoning: showsReasoning)) { item in
            FlowItemRow(item: item, key: key, flipped: $flipped) { path.append(EpicAgentRoute(epic: route.epic, agent: route.agent, slice: $0.id)) }
        }
    }

    @ViewBuilder private func missing(_ epic: FleetEpic, _ list: SessionList) -> some View {
        if epic.live == false { says(unread(epic)) } else if list.loaded { says(Copy.epicsSessionNoTranscript()) } else { EmptyLine(Copy.chatLoading(), loading: true) }
    }

    private func unread(_ epic: FleetEpic) -> String { epic.host.mode == .off ? Copy.epicsSessionFleetOff() : Copy.phoneFleetSessionAway(name: epic.host.name) }

    private func says(_ words: String) -> EmptyLine { EmptyLine(words) }
}
