import CarrierCore
import SwiftUI

/// What a stopped step ends in: the question and its box, the quota piece, or the resume card.
struct EpicStopView: View {
    let step: TimelineStep
    let epic: EpicRef
    /// The question of a stopped epic, which the box under it answers.
    let answer: AnswerPiece?
    /// The choices of an epic stopped on its quota.
    let quota: QuotaPiece?
    let resume: (card: ResumeCard, store: EpicStore)?

    var body: some View {
        switch step.state {
        case .waiting:
            // waiting for its quota it asks nothing; Resume stays for whoever does not want to wait
            if let resume, resume.card.showsButton {
                ResumeCardView(card: resume.card, store: resume.store, epic: epic, quietWords: Copy.epicsQuotaWaitingLine())
            }
        case .stopped:
            if let answer {
                AnswerPieceView(piece: answer, epic: epic, agents: step.agents, resume: resume).id("\(epic.repo)#\(epic.issue) \(answer.stop)")
            } else if let quota {
                QuotaPieceView(piece: quota, epic: epic, agents: step.agents, resume: resume).id("\(epic.repo)#\(epic.issue) \(quota.stop)")
            } else if let resume {
                ResumeCardView(card: resume.card, store: resume.store, epic: epic)
            }
        case .done, .current, .toCome, .ready, .cancelled, .queued, .halfway: EmptyView()
        }
    }
}
