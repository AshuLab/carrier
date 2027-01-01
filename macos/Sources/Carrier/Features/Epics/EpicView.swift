import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// An epic's centre: the header and the epic timeline.
struct EpicView: View {
    let subject: EpicSubject
    let reply: EpicReply?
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
    /// The subagent views open over the timeline, the window's (`WindowShell.subagents`; a slice card opens the one of its lane), and what the
    /// window's header says of it.
    @Binding var subagents: [String]
    @Binding var subagentHeader: SubagentHeader?
    /// The reason and the Resume button of a stopped epic, with the store that remembers a Resume in flight; nil for any other.
    var resume: (card: ResumeCard, store: EpicStore)?
    /// Whether the running engine takes an answer.
    var canAnswer = false
    var quotaCan = QuotaCan()
    var onContinueInTerminal: (SessionSection, ValidResume) -> Void = { _, _ in }
    /// The width the person chose for the chat's column: the timeline follows it.
    @AppStorage(Preference.appearanceMessageWidth) private var messageWidth
    /// Read once when the page appears; a profile changed in Settings shows when the epic is opened again.
    @State private var roles = RoleIdentities.none

    var body: some View {
        let work = subagents.last.flatMap { subagentWork(lane: $0, in: sessions, epic: epicHeader(subject, reply: reply).title) }
        scroll
            .onChange(of: sentWords) { _, words in
                if let words { AccessibilityNotification.Announcement(words).post() }
            }
            // the timeline stays mounted under the subagent view, so Back finds it as it was, but it is not drawn: the subagent view replaces it;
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
                EpicHeaderView(header: epicHeader(subject, reply: reply, off: fleetOff, now: now), mark: GitHubMark.image)
                timeline
            }
            .frame(maxWidth: messageWidth.points).frame(maxWidth: .infinity)
            .padding(.horizontal, Tokens.Space.s20).padding(.top, Tokens.Space.s20).padding(.bottom, Tokens.Space.s20)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .hiddenWhenCovered()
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
        return EpicTimelineView(subject: subject, steps: steps, reply: reply, host: HostConnections.shared.thisMac.id, open: open) { step in
            EpicStopView(step: step, epic: EpicRef(repo: subject.repo, issue: subject.issue), answer: piece, quota: quota, resume: resume)
        }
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
