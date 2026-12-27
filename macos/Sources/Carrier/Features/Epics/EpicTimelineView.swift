import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The epic timeline, drawn from the bottom up: what is to come on top, the current step large, the done ones folded to one line each
/// (`CarrierCore/Epics/EpicTimeline.swift` decides every word).
struct EpicTimelineView: View {
    /// The smoke check reports it.
    static let layout = "timeline, no pinned headers"

    let subject: EpicSubject
    let steps: [TimelineStep]
    var reply: EpicReply?
    var resume: (card: ResumeCard, store: EpicStore)?
    /// The question of a stopped epic, which the box under it answers.
    var answer: AnswerPiece?
    /// The choices of an epic stopped on its quota.
    var quota: QuotaPiece?
    /// Opens the session of an agent, by execution id.
    let open: (String) -> Void
    /// The done steps the person opened.
    @State private var opened: Set<Int> = []

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            ForEach(steps.reversed()) { step in
                HStack(alignment: .top, spacing: Tokens.Space.s16) {
                    TimelineNode(state: step.state)
                        .padding(.top, folded(step) ? Tokens.Space.s6 : Tokens.Space.none)
                    content(step)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, Tokens.Space.s16)
                }
                // the line down to the step before this one: solid for what happened, dashed for what is to come
                .background(alignment: .topLeading) {
                    if step.id > 0 {
                        TimelineLine(dashed: step.state == .toCome)
                            .frame(width: TimelineNode.side).padding(.top, TimelineNode.side)
                    }
                }
            }
        }
    }

    private func folded(_ step: TimelineStep) -> Bool { step.state == .done || step.state == .cancelled }

    @ViewBuilder private func content(_ step: TimelineStep) -> some View {
        switch step.state {
        case .done, .cancelled: done(step)
        case .toCome:
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(step.title).scaledFont(13.5, weight: .semibold)
                if let line = step.line { Text(line).scaledFont(12.5).fixedSize(horizontal: false, vertical: true) }
            }
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .combine)
        case .current, .stopped, .waiting, .halfway, .ready, .queued: large(step)
        }
    }

    private func done(_ step: TimelineStep) -> some View {
        let open = opened.contains(step.id)
        return FoldCard(
            label: step.spoken, open: open, foldable: step.rows.isEmpty == false,
            toggle: { opened.formSymmetricDifference([step.id]) }, summary: step.line, title: step.title
        ) {
            agents(step)
        }
        .foldTrailing {
            HStack(spacing: Tokens.Space.s8) {
                ForEach(step.harnesses, id: \.self) { harness in
                    ProviderMark(name: agentName(harness), size: 13).foregroundStyle(.secondary)
                }
                if let time = step.time { Text(time).foregroundStyle(.secondary) }
            }
        }
    }

    private func large(_ step: TimelineStep) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s10) {
                Text(step.title).scaledFont(17, weight: .bold).accessibilityAddTraits(.isHeader)
                if let detail = step.detail { Text(detail).scaledFont(13).foregroundStyle(.secondary) }
            }
            if let line = step.line { Text(line).scaledFont(14).fixedSize(horizontal: false, vertical: true) }
            if step.state == .ready, let url = epicHeader(subject, reply: reply).prURL.flatMap(browserURL) {
                Button { NSWorkspace.shared.open(url) } label: { Label(Copy.epicsTimelineOpenPr(), icon: .gitPullRequest) }
                    .buttonStyle(CarrierButtonStyle(.primary)).labelStyle(.titleAndIcon)
            }
            if step.rows.isEmpty == false {
                agents(step)
            } else if step.state == .current, case .active(let epic) = subject, isStarting(epic) {
                StartingView(epic: epic, reply: reply)
            }
            if case .stopped = step.state { stop(step) }
            // waiting for its quota it asks nothing; Resume stays for whoever does not want to wait
            if step.state == .waiting, let resume, resume.card.showsButton {
                ResumeCardView(card: resume.card, store: resume.store, epic: EpicRef(repo: subject.repo, issue: subject.issue), quiet: true, quietWords: Copy.epicsQuotaWaitingLine())
            }
        }
    }

    /// A stopped step ends in the question and its box, the quota piece, or the resume card.
    @ViewBuilder private func stop(_ step: TimelineStep) -> some View {
        let epic = EpicRef(repo: subject.repo, issue: subject.issue)
        if let answer, EpicAnswers.standard.answered(epic, stop: answer.stop) == false {
            AnswerPieceView(piece: answer, epic: epic, agents: step.agents, resume: resume).id("\(epic.repo)#\(epic.issue) \(answer.stop)")
        } else if let answer, let note = EpicAnswers.standard.note(epic, stop: answer.stop) {
            Text(note).scaledFont(11.5).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        } else if let quota {
            QuotaPieceView(piece: quota, epic: epic, agents: step.agents, resume: resume).id("\(epic.repo)#\(epic.issue) \(quota.stop)")
        } else if answer == nil, let resume {
            ResumeCardView(card: resume.card, store: resume.store, epic: epic)
        }
    }

    private func agents(_ step: TimelineStep) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            ForEach(Array(step.rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 { Divider() }
                switch row {
                case .you(let answer): TimelineAnswerView(answer: answer).padding(.vertical, Tokens.Space.s12)
                case .agent(let agent): TimelineAgentView(agent: agent) { open(agent.id) }.padding(.vertical, Tokens.Space.s12)
                }
            }
        }
    }
}

/// The avatar of an agent: its account's mark, or its tool's.
struct AgentAvatar: View {
    let agent: TimelineAgent

    var body: some View {
        Avatar(size: AvatarSize(28), shape: .circle) { side in
            // the epic's sessions are This Mac's engine's, and so are their accounts
            if let account = agent.account {
                AccountMark(account: account, host: HostConnections.shared.thisMac.id, icon: agentName(agent.harness), size: side)
            } else {
                ProviderMark(name: agentName(agent.harness), size: side)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The account, the model, the effort and the GitHub identity: only what is set.
struct AgentIdentityLine: View {
    let agent: TimelineAgent

    var body: some View {
        let account = agent.account.map { ProviderIdentityStore.shared.shortName(of: $0, host: HostConnections.shared.thisMac.id) } ?? agentName(agent.harness)
        HStack(spacing: Tokens.Space.s6) {
            Text(account).fontWeight(.medium)
            ForEach([agent.model, effort].compactMap { $0 }.filter { $0.isEmpty == false }, id: \.self) { part in
                Text("· \(part)").foregroundStyle(.secondary)
            }
            if let identity = agent.identity {
                Text("·").foregroundStyle(.secondary)
                Glyph(.robot, size: 12).foregroundStyle(.secondary)
                Text(identity).foregroundStyle(.secondary)
            }
        }
        .scaledFont(12.5).lineLimit(1).truncationMode(.tail)
    }

    private var effort: String? {
        agent.effort.map { id in effortSteps().first { $0.id == id }?.label.lowercased() ?? id }
    }
}

/// The mark of a step on the line.
private struct TimelineNode: View {
    static let side: CGFloat = 20

    let state: TimelineStep.State
    @Environment(\.pieceTheme) private var theme

    var body: some View {
        ZStack {
            switch state {
            case .done: disc(.green, .check)
            case .ready: disc(.green, .check).overlay(Circle().stroke(Color.green.opacity(0.25), lineWidth: 4))
            case .cancelled: disc(.gray, .close)
            case .stopped(let attention): Disc(color: attention == .error ? .red : .orange, mark: "!", shape: .needsAttention, size: Self.side)
            case .queued, .waiting, .halfway: disc(Color.secondary.opacity(0.25), .pauseFilled)
            case .current:
                Circle().strokeBorder(theme.accent, lineWidth: 2)
                Circle().fill(theme.accent).frame(width: 8, height: 8)
            case .toCome: Circle().strokeBorder(Color.secondary.opacity(0.6), lineWidth: 2)
            }
        }
        .frame(width: Self.side, height: Self.side)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private func disc(_ color: Color, _ icon: AppIcon) -> some View {
        Circle().fill(color).overlay { Glyph(icon, size: 10, bold: true).foregroundStyle(.white) }
    }

    private var spoken: String {
        switch state {
        case .done, .ready: Copy.epicsStepSpokenDone()
        case .current: Copy.epicsStepSpokenCurrent()
        case .toCome, .queued, .waiting: Copy.epicsStepSpokenWaiting()
        case .stopped(let attention): attention == .error ? Copy.epicsStepSpokenError() : Copy.epicsStepSpokenInput()
        case .cancelled: Copy.epicsStepSpokenCancelled()
        case .halfway: Copy.fleetOffHalfway()
        }
    }
}

private struct TimelineLine: View {
    let dashed: Bool

    var body: some View {
        GeometryReader { space in
            Path { path in
                path.move(to: CGPoint(x: space.size.width / 2, y: 0))
                path.addLine(to: CGPoint(x: space.size.width / 2, y: space.size.height))
            }
            .stroke(dashed ? Color.secondary.opacity(0.6) : .green, style: StrokeStyle(lineWidth: 2, dash: dashed ? [4, 5] : []))
        }
        .accessibilityHidden(true)
    }
}

/// Who worked and what it said, the whole of it the button that opens its session; while it works, one card under it with its latest action.
private struct TimelineAgentView: View {
    let agent: TimelineAgent
    let toggle: () -> Void
    @State private var hovered = false

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Space.s12) {
            AgentAvatar(agent: agent)
            VStack(alignment: .leading, spacing: Tokens.Space.s10) {
                Button(action: toggle) { words }
                    .buttonStyle(.plain)
                    .onHover { hovered = $0 }
                    .accessibilityHint(Copy.sessionHintOpen())
                if agent.working { action }
            }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s3) {
            HStack(spacing: Tokens.Space.s8) {
                Text(agent.role).scaledFont(13.5, weight: .semibold).underline(hovered).lineLimit(1)
                if let attempt = agent.attempt { Badge(attempt) }
                Spacer(minLength: Tokens.Space.s8)
                if let badge = agent.badge { Badge(badge.text, tone: tone(badge.tone)) }
                if let time = agent.time { Text(time).scaledFont(12).foregroundStyle(.secondary) }
                CardChevron(open: false)
            }
            AgentIdentityLine(agent: agent)
            if let says = agent.says, says.isEmpty == false {
                Text(says).scaledFont(13.5).lineLimit(2).help(says).padding(.top, Tokens.Space.s2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var action: some View {
        let text = agent.action?.text ?? Copy.epicsWorking()
        return FoldCard(
            label: [agent.action?.chip?.label(), text].compactMap { $0 }.joined(separator: ", "), open: false, toggle: toggle, live: FoldLive(),
            titleKey: text,
            titleView: {
                HStack(spacing: Tokens.Space.s8) {
                    if let chip = agent.action?.chip { KindChipView(chip: chip) }
                    Text(text).scaledFont(12.5).lineLimit(1)
                }
            },
            content: { EmptyView() }
        )
        .foldTrailing { if let ms = agent.action?.ms { Text(formatCallDuration(ms)).foregroundStyle(.tertiary) } }
    }

    private func tone(_ tone: TimelineAgent.Tone) -> BadgeTone {
        switch tone {
        case .good: .success
        case .warning: .warning
        case .bad: .danger
        case .neutral: .neutral
        }
    }
}

/// What the person answered, among the agents of its step.
private struct TimelineAnswerView: View {
    let answer: TimelineAnswer
    @Environment(\.pieceTheme) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Space.s12) {
            Glyph(.user, size: 15).foregroundStyle(.white).frame(width: 28, height: 28).background(Circle().fill(theme.accent))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Space.s3) {
                Text(Copy.epicsAnswerYou()).scaledFont(13.5, weight: .semibold)
                if let side = answer.side { Text(side).scaledFont(13.5, weight: .medium) }
                if let option = answer.option { Text(option).scaledFont(13.5, weight: .medium) }
                if let text = answer.text { Text(text).scaledFont(13.5).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
                if answer.files.isEmpty == false {
                    Label(answer.files.joined(separator: ", "), icon: .file).labelStyle(.titleAndIcon).scaledFont(12).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}
