import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// An agent's whole session over the epic's timeline, read only unless its agent is the one that asks: who it is, then its runs oldest first, a cut before the one that answers
/// a review. A running one opens at its end and follows it.
struct AgentSessionView: View {
    /// nil until `sessions` answered, or for a session it does not have.
    let session: AgentSession?
    let sessions: SessionList
    let reply: EpicReply?
    /// Fleet is stopped: what is in memory is shown, and nothing more is read.
    let off: Bool
    let back: () -> Void
    let escapes: Bool
    let onContinueInTerminal: (SessionSection, ValidResume) -> Void
    /// What the person answered, each after the run `above` names.
    var answers: [TimelineAnswer] = []
    var note: String?
    /// The timeline's box, when this session's agent is the one that asks.
    var box: (piece: AnswerPiece, epic: EpicRef, asker: TimelineAgent, resume: (card: ResumeCard, store: EpicStore)?)?
    @State private var flipped: Set<String> = []
    @AppStorage(Preference.appearanceMessageWidth) private var messageWidth

    var body: some View {
        let end: UnitPoint = session?.state == .running ? .bottom : .top
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Tokens.Space.none) {
                if let session {
                    who(session.agent, cut: session.cut)
                    if off, session.runs.contains(where: { run in sessions.sections.first { $0.id == run.id }?.body == .loading }) { stopped }
                    ForEach(session.runs) { run in
                        rows(run, of: session)
                        ForEach(answers.indices.filter { answers[$0].above == run.id }, id: \.self) { TimelineAnswerView(answer: answers[$0]).padding(.vertical, Tokens.Space.s12) }
                    }
                } else if off {
                    stopped
                } else if sessions.loaded {
                    EmptyLine(Copy.epicsSessionNoTranscript()).frame(minHeight: 64)
                } else {
                    LoadingRow()
                }
            }
            .padding(.horizontal, Tokens.Space.s20).padding(.vertical, Tokens.Space.s16)
            .frame(maxWidth: messageWidth.points, alignment: .leading)
            .frame(maxWidth: .infinity)
            .hiddenWhenCovered()
        }
        .defaultScrollAnchor(end, for: .initialOffset)
        .defaultScrollAnchor(end, for: .sizeChanges)
        .safeAreaInset(edge: .bottom, spacing: Tokens.Space.none) {
            VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                if let note { AnswerSavedNote(text: note) }
                if let box {
                    AnswerPieceView(piece: box.piece, epic: box.epic, agents: [box.asker], resume: box.resume).id(box.piece.stop)
                } else {
                    ReadOnlyNote(words: Copy.epicsSessionReadOnly(), backToChat: back, backTitle: Copy.epicsSessionBack(), backLabel: Copy.epicsToolbarBackToOutput())
                }
            }
            .padding(.horizontal, Tokens.Space.s20).padding(.vertical, Tokens.Space.s12)
            .frame(maxWidth: messageWidth.points).frame(maxWidth: .infinity)
            .hiddenWhenCovered()
        }
        // not on the note's Back: a key equivalent runs before the text view, and would take the box's own Esc
        .background {
            if escapes { Button(Copy.epicsSessionBack(), action: escape).keyboardShortcut(.cancelAction).focusable(false).opacity(0).accessibilityHidden(true) }
        }
        .scaledFont(13)
        .background(Color.themeWindow)
    }

    /// While the person writes, Esc is the box's (a dictation, its suggestions, minimize); else it goes back.
    private func escape() {
        if let text = NSApp.keyWindow?.firstResponder as? NSTextView, text.isEditable { text.doCommand(by: #selector(NSResponder.cancelOperation(_:))) } else { back() }
    }

    private var stopped: some View { EmptyLine(Copy.epicsSessionFleetOff()).frame(minHeight: 64) }

    private func who(_ agent: TimelineAgent, cut: Bool) -> some View {
        HStack(spacing: Tokens.Space.s12) {
            AgentAvatar(agent: agent)
            AgentIdentityLine(agent: agent)
            Spacer(minLength: Tokens.Space.s8)
            if let attempt = agent.attempt { Badge(attempt) }
            if cut { Badge(Copy.fleetOffCut()) }
        }
        .padding(Tokens.Space.s12)
        .workCard()
        .padding(.bottom, Tokens.Space.s10)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func rows(_ run: AgentSession.Run, of session: AgentSession) -> some View {
        if let cut = run.cut {
            HStack(spacing: Tokens.Space.s10) {
                VStack { Divider() }
                Text(cut).scaledFont(12, weight: .medium).foregroundStyle(.secondary).lineLimit(1).fixedSize()
                VStack { Divider() }
            }
            .padding(.vertical, Tokens.Space.s10)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
        let section = sessions.sections.first { $0.id == run.id }
        if let section {
            SessionContentView(
                section: section, list: sessions, reply: reply, reviewer: session.agent.identity ?? agentName(session.agent.harness), flipped: $flipped,
                answers: run.answers, off: off,
                // Fleet resumes the run it cut by itself
                onContinueInTerminal: run.id == session.runs.last?.id && session.cut == false ? onContinueInTerminal : nil
            )
        }
        // a transcript that ends in an error has already said why
        if let failure = run.failure, section?.showsError != true {
            FailureBannerView(banner: failedTurnBanner(agent: "", error: failure), host: HostConnections.shared.thisMac.id, copyDetails: true)
                .padding(.horizontal, LogMetrics.iconColumn).padding(.vertical, Tokens.Space.s6)
        }
    }
}
