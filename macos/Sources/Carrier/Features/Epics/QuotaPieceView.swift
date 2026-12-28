import CarrierCore
import CarrierUI
import SwiftUI

/// The choices of an epic stopped on its quota (`CarrierCore/Epics/Quota.swift` decides every word): pick one, then Continue. No text field.
struct QuotaPieceView: View {
    let piece: QuotaPiece
    let epic: EpicRef
    /// The step's agents, newest first: the one that ran out is named under the choices.
    let agents: [TimelineAgent]
    let resume: (card: ResumeCard, store: EpicStore)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var chosen: Int?
    @State private var hovered: Int?
    @State private var controlDown = false
    @State private var minimized = false

    private var busy: Bool { resume?.store.resuming.contains(epic) ?? false }

    var body: some View {
        AskFrame(title: piece.title, subtitle: Copy.epicsQuotaChoose(), icon: .exclamation, minimized: minimized, minimize: minimize) {
            VStack(spacing: Tokens.Space.none) {
                ForEach(Array(piece.choices.enumerated()), id: \.offset) { index, choice in
                    NumberedOptionRow(
                        index: index, label: choice.title, detail: choice.detail, chosen: chosen == index, controlDown: controlDown, hovered: $hovered
                    ) { chosen = chosen == index ? nil : index }
                }
            }
            .padding(.horizontal, -Tokens.Space.s10)
            .controlKey(down: $controlDown)
            .disabled(busy)
            HStack(spacing: Tokens.Space.s10) {
                if let asker = agents.first {
                    Badge {
                        HStack(spacing: Tokens.Space.s5) {
                            ProviderMark(name: agentName(asker.harness), size: 12)
                            Text(asker.role)
                        }
                    }
                }
                Spacer(minLength: 0)
                Button(busy ? Copy.epicsResuming() : Copy.epicsQuotaContinue()) { go() }
                    .buttonStyle(.carrier(.primary)).disabled(chosen == nil || busy)
            }
            // the quiet card below shows the refusal; without it, here
            if resume?.card.showsButton != true, let refusal = resume?.store.resumeRefusals[epic] { ProblemLine(text: refusal, size: 11.5) }
            if let resume, resume.card.showsButton {
                ResumeCardView(card: resume.card, store: resume.store, epic: epic, quietWords: Copy.epicsQuotaUnchanged())
            }
        }
    }

    private func minimize(_ value: Bool) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { minimized = value }
    }

    private func go() {
        guard let chosen, piece.choices.indices.contains(chosen), let store = resume?.store, busy == false else { return }
        let action = piece.choices[chosen].action
        store.startResuming(epic)
        let (path, epic) = (controlSocketPath(), epic)
        DispatchQueue.global().async {
            let result = switch action {
            case .wait: waitForQuota(socketPath: path, repo: epic.repo, issue: epic.issue)
            case .move(let move): moveQuota(socketPath: path, repo: epic.repo, issue: epic.issue, move: move)
            }
            DispatchQueue.main.async {
                if case .wait = action {
                    store.answeredWait(epic, refusal: quotaFailureWords(result, waiting: true))
                } else {
                    store.answeredResume(epic, refusal: quotaFailureWords(result, waiting: false))
                }
            }
        }
    }
}
