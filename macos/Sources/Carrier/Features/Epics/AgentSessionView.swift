import CarrierCore
import CarrierUI
import SwiftUI

/// An agent's whole session over the epic's timeline, read only: who it is, then its runs oldest first, a cut before the one that answers
/// a review. A running one opens at its end and follows it.
struct AgentSessionView: View {
    /// nil until `sessions` answered, or for a session it does not have.
    let session: AgentSession?
    let sessions: SessionList
    let reply: EpicReply?
    let back: () -> Void
    let escapes: Bool
    let onContinueInTerminal: (SessionSection, ValidResume) -> Void
    @State private var flipped: Set<String> = []
    @AppStorage(Preference.appearanceMessageWidth) private var messageWidth

    var body: some View {
        let end: UnitPoint = session?.state == .running ? .bottom : .top
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Tokens.Space.none) {
                if let session {
                    who(session.agent)
                    ForEach(session.runs) { run in rows(run, of: session) }
                } else if sessions.loaded {
                    EmptyLine(Copy.epicsSessionNoTranscript()).frame(minHeight: 64)
                } else {
                    LoadingRow()
                }
            }
            .padding(.horizontal, Tokens.Space.s20).padding(.vertical, Tokens.Space.s16)
            .frame(maxWidth: messageWidth.points, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(end, for: .initialOffset)
        .defaultScrollAnchor(end, for: .sizeChanges)
        // the answer box of an agent that asks goes here, over the note
        .safeAreaInset(edge: .bottom, spacing: Tokens.Space.none) {
            ReadOnlyNote(words: Copy.epicsSessionReadOnly(), backToChat: back, backTitle: Copy.epicsToolbarBackToOutput())
                .keyboardShortcut(escapes ? .cancelAction : nil)
                .padding(.horizontal, Tokens.Space.s20).padding(.vertical, Tokens.Space.s12)
                .frame(maxWidth: messageWidth.points).frame(maxWidth: .infinity)
        }
        .scaledFont(13)
        .background(Color.themeWindow)
    }

    private func who(_ agent: TimelineAgent) -> some View {
        HStack(spacing: Tokens.Space.s12) {
            AgentAvatar(agent: agent)
            AgentIdentityLine(agent: agent)
            Spacer(minLength: Tokens.Space.s8)
            if let attempt = agent.attempt { Badge(attempt) }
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
                onContinueInTerminal: run.id == session.runs.last?.id ? onContinueInTerminal : nil
            )
        }
        // a transcript that ends in an error has already said why
        if let failure = run.failure, section?.showsError != true {
            FailureBannerView(banner: failedTurnBanner(agent: "", error: failure), host: HostConnections.shared.thisMac.id, copyDetails: true)
                .padding(.horizontal, LogMetrics.iconColumn).padding(.vertical, Tokens.Space.s6)
        }
    }
}
