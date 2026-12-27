import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// An epic's centre: the header, the two tabs and, in the first, the epic timeline.
struct EpicView: View {
    let subject: EpicSubject
    let reply: EpicReply?
    let filesChanged: Int
    let sessions: SessionList
    /// The `sessions` reply as it came, which the timeline is built from; `sessions` has the transcripts of the open ones.
    let sessionsReply: SessionsReply?
    /// The snapshot's running sessions, each with what it did last.
    let live: [PanelSnapshot.Session]
    let slots: PanelSnapshot.Slots?
    var fleetStopping = false
    /// The snapshot's time, ms since epoch.
    let now: Int
    /// The session open over the timeline, which stays mounted under it so Back finds it as it was.
    let agent: String?
    let open: (String) -> Void
    let back: () -> Void
    /// Whether Esc goes back: not while something over the page takes it.
    let escapes: Bool
    /// Fleet is stopped and this is what was kept of it: nothing here asks the engine.
    var fleetOff = false
    /// The subagent views open over the tab, the window's (`WindowShell.subagents`; a slice card opens the one of its lane), and what the
    /// window's header says of it.
    @Binding var subagents: [String]
    @Binding var subagentHeader: SubagentHeader?
    /// What the Files changed tab draws, once the window has the `files` reply.
    var filesModel = FilesChangedModel.empty
    /// The reason and the Resume button of a stopped epic, with the store that remembers a Resume in flight; nil for any other.
    var resume: (card: ResumeCard, store: EpicStore)?
    /// Whether the running engine takes an answer.
    var canAnswer = false
    var quotaCan = QuotaCan()
    /// The file rows that are open and their fragments; nil when the engine cannot be asked (the rows do not open).
    var fileDiffs: FileDiffs?
    var onContinueInTerminal: (SessionSection, ValidResume) -> Void = { _, _ in }
    /// The width the person chose for the chat's column: the timeline follows it.
    @AppStorage(Preference.appearanceMessageWidth) private var messageWidth
    @State private var tab = EpicTab.agentOutput
    /// Read once when the tab appears; a profile changed in Settings shows when the epic is opened again.
    @State private var roles = RoleIdentities.none

    var body: some View {
        let work = subagents.last.flatMap { subagentWork(lane: $0, in: sessions, epic: epicHeader(subject, reply: reply).title) }
        scroll
            .onChange(of: sentWords) { _, words in
                if let words { AccessibilityNotification.Announcement(words).post() }
            }
            .onChange(of: tab, initial: true) { fileDiffs?.shown.wrappedValue = tab == .filesChanged }
            // the tab stays mounted under the subagent view, so Back finds it as it was, but it is not drawn: the subagent view replaces it;
            // nothing under it takes keys or taps
            .covered(by: agent != nil || subagents.isEmpty == false)
            .overlay {
                if let agent {
                    agentPage(agent)
                    .id(agent)
                    .covered(by: subagents.isEmpty == false)
                }
            }
            .overlay {
                if let work {
                    SubagentView(work: work, backToChat: { subagents = [] }, backTitle: Copy.epicsToolbarBackToSession())
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.themeWindow)
                }
            }
            .environment(\.openSubagent) { subagents = [$0] }
            .environment(\.epicRepo, subject.repo)
            // a card whose lane is gone leaves no view open
            .onChange(of: work?.header, initial: true) { _, shown in
                subagentHeader = shown
                if shown == nil { subagents = [] }
            }
            .task {
                // the names of the bots come from This Mac's server (`getEngineConfig`): asked when the epic first appears, then kept by the store
                if case .unasked = ThisMacStores.engineConfig { await ThisMacStores.readEngineConfig() }
                roles = RoleIdentities(config: EngineConfigStore.shared.file(host: HostConnections.shared.thisMac.id))
            }
    }

    /// What is said aloud once the engine has the answer of this stop.
    private var sentWords: String? {
        guard case .active(let epic) = subject else { return nil }
        let ref = EpicRef(repo: epic.repo, issue: epic.issue), stop = answerStop(epic)
        return EpicAnswers.standard.answered(ref, stop: stop) ? EpicAnswers.standard.note(ref, stop: stop) ?? Copy.epicsAnswerSent() : nil
    }

    private func agentPage(_ agent: String) -> some View {
        let session = agentSession(agent, subject, sessions: sessionsReply, reply: reply, roles: roles, off: fleetOff, now: now)
        let (ref, piece, _, steps) = built
        let asker: TimelineAgent? = if case .active(let epic) = subject { session?.asker(of: epic, in: steps) } else { nil }
        let note = steps.first { step in step.agents.contains { agent in session?.runs.contains { $0.id == agent.id } == true } }?.note
        return AgentSessionView(
            session: session, sessions: sessions, reply: reply, off: fleetOff, back: back, escapes: escapes, onContinueInTerminal: onContinueInTerminal,
            answers: steps.flatMap(\.answers), note: note, box: piece.flatMap { piece in asker.map { (piece, ref, $0, resume) } }
        )
    }

    private var scroll: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.s18) {
                EpicHeaderView(header: epicHeader(subject, reply: reply, off: fleetOff, now: now))
                UnderlineTabs(
                    items: EpicTab.allCases.map { item in
                        UnderlineTabs.Item(id: item, title: item.title(), icon: item.icon, count: item == .filesChanged && filesChanged > 0 ? "\(filesChanged)" : nil)
                    },
                    selection: $tab
                )
                tabContent
            }
            .padding(.horizontal, Tokens.Space.s20).padding(.top, Tokens.Space.s20).padding(.bottom, Tokens.Space.s20)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .hiddenWhenCovered()
        }
    }

    @ViewBuilder private var tabContent: some View {
        switch tab {
        case .agentOutput:
            timeline.frame(maxWidth: messageWidth.points).frame(maxWidth: .infinity)
        case .filesChanged:
            FilesChangedView(model: filesModel, fileDiffs: fileDiffs)
        }
    }

    // never waits for `sessions`: a stopped epic's reason and Resume come from the snapshot
    private var built: (ref: EpicRef, piece: AnswerPiece?, quota: QuotaPiece?, steps: [TimelineStep]) {
        let ref = EpicRef(repo: subject.repo, issue: subject.issue)
        let piece: AnswerPiece? = if case .active(let epic) = subject { answerPiece(epic, sessions: sessionsReply, canAnswer: canAnswer, running: fleetOff == false) } else { nil }
        // not from the piece: there is none with Fleet stopped, and the saved answer is still saved
        let stop: String? = if case .active(let epic) = subject, epic.status == .needsHuman { answerStop(epic) } else { nil }
        let answered = stop.map { EpicAnswers.standard.answered(ref, stop: $0) } ?? false
        let quota: QuotaPiece? = if case .active(let epic) = subject {
            quotaPiece(epic, can: quotaCan, running: fleetOff == false && fleetStopping == false, now: now, name: { agentName(ProviderIdentityStore.shared.shortName(of: $0, host: HostConnections.shared.thisMac.id)) })
        } else { nil }
        let steps = epicTimeline(
            subject, sessions: sessionsReply, reply: reply, live: live, slots: slots, roles: roles, answers: EpicAnswers.standard.answers(ref, reply: reply),
            answering: piece != nil && answered == false, choosing: quota != nil, answered: answered, note: stop.flatMap { EpicAnswers.standard.note(ref, stop: $0) }, off: fleetOff, stopping: fleetStopping, now: now
        )
        return (ref, piece, quota, steps)
    }

    private var timeline: some View {
        let (_, piece, quota, steps) = built
        return EpicTimelineView(subject: subject, steps: steps, reply: reply, resume: resume, answer: piece, quota: quota, open: open)
    }
}

extension EnvironmentValues {
    /// Under another page (`covered(by:)`): SwiftUI's `opacity` and `disabled` leave an AppKit view with the keyboard.
    @Entry var isCovered = false
}

extension View {
    /// Under another view: kept as it is, but not drawn, and it takes no keys or taps.
    func covered(by other: Bool) -> some View {
        opacity(other ? 0 : 1).disabled(other).accessibilityHidden(other).environment(\.isCovered, other)
    }

    /// For what a `ScrollView` of a page holds: `accessibilityHidden` on the scroll view or above it does not reach it.
    func hiddenWhenCovered() -> some View { modifier(HiddenWhenCovered()) }
}

private struct HiddenWhenCovered: ViewModifier {
    @Environment(\.isCovered) private var covered

    func body(content: Content) -> some View { content.accessibilityHidden(covered) }
}

/// The title block: the state's glyph centred beside the title, and under it a pill with the state in words, the repository and
/// the issue as chips, and the labels. The PR is not here, the header has it.
private struct EpicHeaderView: View {
    let header: EpicHeader

    var body: some View {
        HStack(alignment: .center, spacing: Tokens.Space.s14) {
            HeaderGlyph(state: header.state, attention: header.attention)
            VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                Text(header.title).font(.title2.weight(.bold)).lineLimit(2)
                FlowLayout(spacing: Tokens.Space.s8) {
                    StatePill(state: header.state, attention: header.attention, text: header.status, help: header.reason)
                    if let url = URL(string: "https://github.com/\(header.repo)") {
                        Button { NSWorkspace.shared.open(url) } label: { Chip(text: header.repo, mark: GitHubMark.image, opens: true) }
                            .buttonStyle(.plain).help(Copy.epicsOpenRepository())
                    }
                    if let url = browserURL(header.issueURL) {
                        Button { NSWorkspace.shared.open(url) } label: { Chip(text: "#\(header.issue)", mark: nil, opens: true) }
                            .buttonStyle(.plain).help(Copy.epicsOpenIssueHelp())
                    }
                    if header.single { Badge(Copy.sidebarSingleIssue()) }
                    ForEach(header.labels, id: \.self) { label in
                        Badge(label)
                    }
                }
            }
        }
    }
}

/// The state's glyph at header size: a ring that turns, an orange disc with a mark, a hollow circle or a blue disc with a tick.
private struct HeaderGlyph: View {
    let state: EpicMenuState
    var attention: Attention?

    var body: some View {
        Group {
            switch state {
            case .running: SpinningRing(diameter: 26, lineWidth: 3)
            case .needsYou: disc(attention == .error ? .red : .orange, "!", state.shape(attention: attention))
            case .ready: disc(.blue, "✓", .ready)
            case .done: disc(.green, "✓", nil)
            case .cancelled: disc(.gray, "✕", nil)
            case .waiting: Circle().strokeBorder(Color.gray, lineWidth: 3).frame(width: 24, height: 24)
            }
        }
        .frame(width: 30, height: 30)
        .accessibilityHidden(true)
    }

    private func disc(_ color: Color, _ mark: String, _ shape: StateShape?) -> some View {
        Disc(color: color, mark: mark, shape: shape, size: 30)
    }
}

private struct StatePill: View {
    let state: EpicMenuState
    var attention: Attention?
    let text: String
    var help: String?
    @AppStorage(Preference.appearanceStatesByShape) private var byShape

    var body: some View {
        let tone: BadgeTone = switch state {
        case .running, .done: .success
        case .needsYou: attention == .error ? .danger : .warning
        case .ready: .info
        case .waiting, .cancelled: .neutral
        }
        let shape = byShape ? state.shape(attention: attention) : nil
        Badge(text, tone: tone, icon: shape.map(stateSymbol), dot: shape == nil).help(help ?? text)
    }
}

/// A pill of the header; one that opens GitHub ends in the arrow of an external link, and the repository's starts with its mark.
private struct Chip: View {
    let text: String
    let mark: Image?
    let opens: Bool

    var body: some View {
        Badge {
            HStack(spacing: Tokens.Space.s5) {
                if let mark { mark.renderingMode(.template).resizable().scaledToFit().frame(width: 13, height: 13) }
                Text(text).lineLimit(1)
                if opens { Glyph(.arrowUpRight, size: 9).opacity(0.8) }
            }
        }
    }
}

private extension EpicTab {
    var icon: AppIcon {
        switch self {
        case .agentOutput: .terminal
        case .filesChanged: .fileText
        }
    }
}

/// The epic's links in the window's header, the size of the other pills (Search and Filter, Pause and Stop): its pull request (when it
/// has one) and its issue. Each shows only when the engine gave a web link.
struct EpicLinks: View {
    let prURL: String?
    let issueURL: String?

    var body: some View {
        let pr = prURL.flatMap(browserURL), issue = issueURL.flatMap(browserURL)
        HStack(spacing: Tokens.Space.none) {
            if let pr { ToolbarPillButton(title: Copy.epicsOpenPr(), mark: GitHubMark.image) { NSWorkspace.shared.open(pr) }.help(Copy.epicsOpenPullRequestHelp()) }
            if let issue { ToolbarPillButton(title: Copy.epicsOpenIssue(), icon: .hash) { NSWorkspace.shared.open(issue) }.help(Copy.epicsOpenIssueHelp()) }
        }
    }
}
