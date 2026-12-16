import CarrierCore
import CarrierUI
import SwiftUI

/// The tasks the agent handed to other agents, drawn as the rest of its work: the work card and its 30 pt line. One agent is the line alone; several are a line that
/// sums them up over a row each, open while any of them runs and folded once all ended, unless the person chose otherwise. A row opens to the task, what it waits for
/// and what it answered.
struct DelegationCard: View {
    let reaches: [SessionReach]
    /// The host of the session that delegated: its agents are that host's.
    let host: String
    let rowId: String
    @Environment(\.feedActions) private var actions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var local = FeedRowState()

    private struct Agent {
        let reach: SessionReach
        let state: DelegationState
        var name: String { reach.agent ?? "" }
        var task: String { reach.detail ?? "" }
    }

    private func held(_ id: String) -> FeedRowState { actions.model?.state(ofRow: id) ?? local }

    private var agents: [Agent] {
        let parent = ReferenceCatalog.of(host).sessions.first { $0.id == actions.sessionId }
        return reaches.map { reach in
            Agent(reach: reach, state: reach.delegationState(child: parent?.children.first { $0.id == reach.childId }, parentListed: parent != nil))
        }
    }

    var body: some View {
        let agents = agents
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            if agents.count == 1 { one(agents[0]) } else { several(agents) }
        }
        .padding(.horizontal, Tokens.Space.s10)
        .workCard()
    }

    @ViewBuilder private func one(_ agent: Agent) -> some View {
        let id = rowId + "/0"
        let open = held(id).choice ?? false
        Button { flipCard { held(id).choice = !open } } label: { line(agent, alone: true, open: open) }
            .buttonStyle(.plain)
            .accessibilityLabel(spoken(agent))
            .accessibilityValue(open ? Copy.chatReachOpened() : Copy.chatReachFolded())
        problem(agent)
        if open { detail(agent) }
    }

    @ViewBuilder private func several(_ agents: [Agent]) -> some View {
        let running = agents.contains { $0.state.running }
        let open = held(rowId).choice ?? running
        Button { flipCard { held(rowId).choice = !open } } label: { summary(agents, open: open) }
            .buttonStyle(.plain)
            .accessibilityLabel("\(Copy.chatDelegationTitle()), \(delegationSummary(agents.map(\.state)))")
            .accessibilityValue(open ? Copy.chatReachOpened() : Copy.chatReachFolded())
        if open {
            SettingsDivider().padding(.horizontal, -Tokens.Space.s10)
            VStack(spacing: Tokens.Space.none) {
                ForEach(Array(agents.enumerated()), id: \.offset) { index, agent in row(agent, id: "\(rowId)/\(index)", dimmed: running && agent.state == .done) }
            }
            .padding(.horizontal, -Tokens.Space.s6).padding(.vertical, Tokens.Space.s4)
        }
    }

    @ViewBuilder private func row(_ agent: Agent, id: String, dimmed: Bool) -> some View {
        let open = held(id).choice ?? false
        HoverRow(action: { flipCard { held(id).choice = !open } }) { _ in
            line(agent, alone: false, open: open).padding(.horizontal, Tokens.Space.s6).opacity(dimmed ? 0.55 : 1)
        }
        .background { if agent.state == .working { LiveRowFill() } }
        .accessibilityLabel(spoken(agent))
        .accessibilityValue(open ? Copy.chatReachOpened() : Copy.chatReachFolded())
        problem(agent).padding(.horizontal, Tokens.Space.s6)
        if open { detail(agent).padding(.horizontal, Tokens.Space.s6) }
    }

    private func spoken(_ agent: Agent) -> String { [Copy.chatReachDelegated() + " " + agent.name, agent.task, agent.state.words()].joined(separator: ", ") }

    // MARK: the lines

    private func summary(_ agents: [Agent], open: Bool) -> some View {
        let states = agents.map(\.state)
        let size = AvatarSize(LogMetrics.node)
        let quiet = AvatarFill.soft(.primary, opacity: 0.14)
        return HStack(spacing: Tokens.Space.s10) {
            LeadView(lead: lead(states), reduceMotion: reduceMotion)
            Text(Copy.chatDelegationTitle()).scaledFont(12.5, weight: .semibold)
            AvatarGroup(Array(agents.enumerated()), id: \.offset, max: 4, size: size, shape: .circle, label: agents.map(\.name).joined(separator: ", "), fill: quiet) { _, agent in
                Avatar(size: size, shape: .circle, fill: quiet) { _ in AccountMark(account: agent.name, host: host, size: LogMetrics.nodeGlyph + 2) }.help(agent.name)
            }
            Text(delegationSummary(states)).scaledFont(12.5).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: Tokens.Space.s8)
            time(running: states.contains { $0.running }, from: agents.map(\.reach.startedAt).min(), to: agents.compactMap(\.reach.endedAt).max())
            CardChevron(open: open, width: 16)
        }
        .scaledFont(12, weight: .medium).monospacedDigit()
        .frame(height: 30)
        .contentShape(Rectangle())
    }

    private func line(_ agent: Agent, alone: Bool, open: Bool) -> some View {
        HStack(spacing: Tokens.Space.s10) {
            LeadView(lead: lead([agent.state]), reduceMotion: reduceMotion)
            if alone { Text(Copy.chatReachDelegated()).scaledFont(12.5, weight: .semibold).fixedSize() }
            Badge {
                HStack(spacing: Tokens.Space.s4) {
                    AccountMark(account: agent.name, host: host, size: 11)
                    Text(agent.name).lineLimit(1)
                }
            }
            .fixedSize()
            Text(agent.task.split(separator: "\n").first.map(String.init) ?? "").scaledFont(12.5, weight: alone ? .regular : .semibold)
                .foregroundStyle(alone ? .secondary : .primary).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: Tokens.Space.s8)
            trail(agent.state)
            time(running: agent.state.running, from: agent.reach.startedAt, to: agent.reach.endedAt)
            CardChevron(open: open, width: 16)
        }
        .scaledFont(12, weight: .medium).monospacedDigit()
        .frame(height: 30)
        .contentShape(Rectangle())
    }

    /// The mark at the start of a line: what asks for the person first, then what runs, then what went wrong.
    private func lead(_ states: [DelegationState]) -> ChatToolGroupView.Lead {
        if states.contains(.needsYou) { return .waiting }
        if states.contains(.working) { return .ring }
        if states.contains(.failed) || states.contains(.usageLimit) { return .failed }
        return states.allSatisfy { $0 == .done } ? .done : .stopped
    }

    /// The word at the right, for a state the mark does not say enough of.
    @ViewBuilder private func trail(_ state: DelegationState) -> some View {
        switch state {
        case .needsYou: Badge(state.words(), tone: .warning).fixedSize()
        case .failed: Text(state.words()).foregroundStyle(.red).fixedSize()
        case .usageLimit: Text(state.words()).foregroundStyle(.orange).fixedSize()
        case .interrupted: Text(state.words()).foregroundStyle(.secondary).fixedSize()
        case .working, .done, .ended: EmptyView()
        }
    }

    /// How long it has run, or how long it took; nothing when no poll saw it end.
    @ViewBuilder private func time(running: Bool, from start: Int?, to end: Int?) -> some View {
        if let start {
            if running {
                TickingTimeline(every: 1) { context in duration(Int(context.date.timeIntervalSince1970 * 1000) - start) }
            } else if let end {
                duration(end - start)
            }
        }
    }

    private func duration(_ ms: Int) -> some View { Text(formatCallDuration(max(0, ms))).foregroundStyle(.tertiary).fixedSize() }

    // MARK: what is under a line

    @ViewBuilder private func problem(_ agent: Agent) -> some View {
        if let problem = agent.reach.problem, problem.isEmpty == false {
            Text(problem).scaledFont(12).foregroundStyle(.red).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                .padding(.leading, Tokens.Space.s28).padding(.bottom, Tokens.Space.s8)
        }
    }

    private func detail(_ agent: Agent) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s4) {
            let chosen = [agent.reach.model, agent.reach.effort].compactMap { $0 }.joined(separator: " · ")
            if chosen.isEmpty == false { Text(chosen).scaledFont(11).foregroundStyle(.tertiary) }
            if agent.task.isEmpty == false {
                Text(Copy.chatDelegationTask()).sectionLabel()
                Text(agent.task).scaledFont(12).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            if agent.state == .needsYou, agent.reach.asks.isEmpty == false {
                Text(Copy.chatDelegationAsks()).sectionLabel().padding(.top, Tokens.Space.s4)
                ForEach(Array(agent.reach.asks.enumerated()), id: \.offset) { _, ask in
                    Text(ask).codeFont(11.5).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let answer = agent.reach.answer {
                Text(Copy.chatDelegationAnswer()).sectionLabel().padding(.top, Tokens.Space.s4)
                MarkdownView(text: answer, ended: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, Tokens.Space.s28).padding(.bottom, Tokens.Space.s10)
    }
}
