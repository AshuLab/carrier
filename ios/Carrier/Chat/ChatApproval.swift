import CarrierCore
import CarrierUI
import SwiftUI

/// What the session waits for, over the message box as on the Mac: the first approval in the order it was asked (a permission with the provider's choices, an `AskUserQuestion`, a plan, which is the permission card with its text as the argument), and a count of the ones behind it.
/// A provider run's approval (`ConversationModel.takesMessages` is false) is the same card, answered the same way: the run waits for it and so does the session that started it.
/// An answer goes to the host once: the card is disabled until the host answers, so a second tap cannot ask a refusal of what the first one did.
struct ChatApproval: View {
    let model: ConversationModel
    @State private var sending = false

    var body: some View {
        let approvals = pendingApprovals(model.rows)
        if let card = approvals.first {
            Group {
                if card.questions.isEmpty {
                    ApprovalCardView(card: card, behind: approvals.count - 1, answer: { approval, choice in send { await model.answer(approval, choice: choice) } }) { ApprovalArgumentView(text: $0) }
                } else {
                    QuestionCardView(card: card, behind: approvals.count - 1) { approval, choice, answers in send { await model.answer(approval, choice: choice, answers: answers) } }
                        .id(card.approvalId)
                }
            }
            .disabled(sending)
            .opacity(sending ? 0.6 : 1)
            .padding(.horizontal, Tokens.Space.s12)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func send(_ answer: @escaping () async -> Void) {
        guard sending == false else { return }
        sending = true
        Task {
            await answer()
            sending = false
        }
    }
}

/// The tool's argument (the command, the plan's text) as plain text that wraps, can be selected, and has a Copy: the phone's own block where the Mac draws a code block.
struct ApprovalArgumentView: View {
    let text: String
    @State private var copied = false

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Space.s4) {
            Text(text).codeFont(12).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, Tokens.Space.s10)
            Button {
                UIPasteboard.general.string = text
                copied = true
            } label: {
                Glyph(copied ? .check : .copy, size: 14).foregroundStyle(.secondary).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel(copied ? Copy.pieceCopied() : Copy.chatCopy())
        }
        .padding(.leading, Tokens.Space.s12)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous).fill(Color.primary.opacity(0.06)))
    }
}

/// Where the message box would be in a run: it takes nothing from the person but the answer to what it asks, which is the card above. The way back is the session that started it.
struct RunReadOnlyNote: View {
    let back: () -> Void

    var body: some View {
        AlertView(icon: .lock, title: Copy.chatRunReadOnly(), action: (Copy.chatSubagentBackToChat(), back), actionIcon: .chevronLeft)
            .padding(.horizontal, Tokens.Space.s12)
    }
}
