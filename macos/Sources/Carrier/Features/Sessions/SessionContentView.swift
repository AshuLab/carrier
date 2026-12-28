import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// One run of an agent's session: its transcript, what its review found, how it ended and Continue in Terminal. It draws rows of the
/// caller's lazy stack, so only what is on screen is built.
struct SessionContentView: View {
    let section: SessionSection
    let list: SessionList
    /// The epic's rounds and slices: what a review found and which slices wait. nil until the engine answers.
    var reply: EpicReply?
    /// Who wrote the review of the findings card.
    let reviewer: String
    @Binding var flipped: Set<String>
    /// A fix run: it starts with what the review it answers left.
    let answers: Bool
    /// Fleet is stopped: a transcript that is not in memory is not on its way, and the page says so.
    let off: Bool
    /// nil for a run that is not the session's last: there is one Continue in Terminal.
    let onContinueInTerminal: ((SessionSection, ValidResume) -> Void)?

    var body: some View {
        if answers, let card = findingsCard(reply, stage: section.stage, round: section.round) { findings(card, merged: false) }
        // a run that ended with nothing to show had its transcript purged, or never wrote one
        if off, section.body == .loading {
        } else if section.unreadable {
            EmptyLine(Copy.epicsSessionUnreadable()).frame(minHeight: 64).sessionRow()
        } else if section.state != .running, section.body == .items([]) || section.body == .tail([]) {
            EmptyLine(Copy.epicsSessionNoTranscript()).frame(minHeight: 64).sessionRow()
        } else {
            TranscriptRows(content: section.body, flipped: $flipped)
        }
        // the reviewer's verification is the foot of its findings card; a stop keeps its own row
        // round numbers restart after a requeue: only the newest session of a round shows what the round found
        let latestOfRound = list.sections.last { $0.stage == section.stage && $0.round == section.round }?.id == section.id
        let found = latestOfRound && section.stage == "review" ? findingsCard(reply, stage: section.stage, round: section.round) : nil
        let merged = found != nil && section.result?.tone != .stop
        if let found { findings(found, merged: merged) }
        if let result = section.result, merged == false { ResultCardView(card: result, open: resultOpen, toggle: toggleResult) }
        if let onContinueInTerminal { ContinueInTerminalView(section: section) { resume in onContinueInTerminal(section, resume) } }
    }

    private func findings(_ card: FindingsCard, merged: Bool) -> some View {
        FindingsCardView(
            card: card, reviewer: section.stage == "review" ? reviewer : nil,
            verification: merged ? section.result?.ci : nil, evidenceOpen: resultOpen, toggleEvidence: toggleResult
        )
        .padding(.horizontal, LogMetrics.iconColumn).padding(.vertical, Tokens.Space.s4)
    }

    private var resultOpen: Bool { flipped.contains("result:\(section.id)") }
    private func toggleResult() { flipped.formSymmetricDifference(["result:\(section.id)"]) }
}

extension View {
    /// A row inside a session's content: the whole width, its content at the left.
    func sessionRow() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// What the agent says it checked, in the flat block of a command's output, under the line of a card.
struct EvidenceBlock: View {
    let text: String

    var body: some View {
        Text(linkedText(text)).scaledFont(11, design: .monospaced).foregroundStyle(.secondary).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s8)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(Color.secondary.opacity(0.1)))
            .padding(.horizontal, Tokens.Space.s8).padding(.bottom, Tokens.Space.s8)
    }
}

/// The agent's closing report, the foot of the session under a hairline: one row like those of the log (a glyph, how it ended, the
/// CI verdict) that opens on the evidence in the flat block of a command's output. A stop's reason is drawn under the row, never
/// behind a click. The summary is not drawn: it is the engine's hand-off to the next agent, and the agent's last message above
/// already tells the person.
struct ResultCardView: View {
    let card: ResultCard
    let open: Bool
    let toggle: () -> Void

    var body: some View {
        var fold = FoldCard(
            label: resultAccessibilityLabel(card), open: open, foldable: card.hasDetails, toggle: toggle,
            status: .mark(icon, tone), summary: verdict.map { "· \($0)" }, alert: alert, title: card.outcome
        ) {
            if let ci = card.ci { EvidenceBlock(text: ci.evidence) }
        }
        // a stop's reason is drawn under the row, never behind a click
        if let reason = card.reason {
            fold = fold.foldFooter {
                Text(linkedText(reason)).scaledFont(12).foregroundStyle(tint).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s8)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(tint.opacity(0.14)))
                    .padding(.horizontal, Tokens.Space.s8)
            }
        }
        return fold
            .padding(.horizontal, LogMetrics.iconColumn).padding(.vertical, Tokens.Space.s4)
            .sessionRow()
    }

    /// The CI verdict beside the outcome while it is fine, and in the alert's place (in red) when it is not.
    private var verdict: String? { card.ci.flatMap { verdictIsFine($0.verdict) ? ciVerdictText($0.verdict) : nil } }
    private var alert: String? { card.ci.flatMap { verdictIsFine($0.verdict) ? nil : ciVerdictText($0.verdict) } }

    private func verdictIsFine(_ word: String) -> Bool { word == "passed" || word == "absent" }

    private var icon: AppIcon {
        switch card.tone {
        case .good: .checkCircle
        case .warning: .warning
        case .stop: .user
        }
    }

    private var tone: FoldTone {
        switch card.tone {
        case .good: .good
        case .warning: .warning
        case .stop: .bad
        }
    }

    private var tint: Color {
        switch card.tone {
        case .good: .green
        case .warning: .orange
        case .stop: .red
        }
    }
}
