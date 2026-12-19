import CarrierCore
import CarrierUI
import SwiftUI

/// What the session waits for, over the message box as on the Mac: the first approval in the order it was asked (a permission with the provider's choices, an `AskUserQuestion`, a plan, which is the permission card with its text as the argument), and a count of the ones behind it.
/// A run another session started takes nothing from the person (`ConversationModel.takesMessages`), so its approval is shown and not answerable, with the note that says so where the message box would be.
/// An answer goes to the host once: the card is disabled until the host answers, so a second tap cannot ask a refusal of what the first one did.
struct ChatApproval: View {
    let model: ConversationModel
    @State private var sending = false

    var body: some View {
        let approvals = pendingApprovals(model.rows)
        if let card = approvals.first {
            Group {
                if model.takesMessages {
                    answerable(card, behind: approvals.count - 1)
                } else {
                    readOnly(card)
                }
            }
            .padding(.horizontal, Tokens.Space.s12)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    @ViewBuilder private func answerable(_ card: ApprovalCard, behind: Int) -> some View {
        Group {
            if card.questions.isEmpty {
                ApprovalCardView(card: card, behind: behind, answer: { approval, choice in send { await model.answer(approval, choice: choice) } }) { ApprovalArgumentView(text: $0) }
            } else {
                QuestionCardView(card: card, behind: behind) { approval, choice, answers in send { await model.answer(approval, choice: choice, answers: answers) } }
                    .id(card.approvalId)
            }
        }
        .disabled(sending)
        .opacity(sending ? 0.6 : 1)
    }

    /// A run's approval: the card with its choices dimmed, or for a question its text and options in a line.
    @ViewBuilder private func readOnly(_ card: ApprovalCard) -> some View {
        if let first = card.questions.first {
            AlertView(.warning, icon: .question, title: first.question, line: first.options.map(\.label).joined(separator: " · "))
        } else {
            ApprovalCardView(card: card, behind: 0, answerable: false, answer: { _, _ in }) { ApprovalArgumentView(text: $0) }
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

/// Where the message box would be in a run: it takes nothing from the person.
struct RunReadOnlyNote: View {
    var body: some View {
        HStack(spacing: Tokens.Space.s10) {
            Glyph(.lock, size: 14).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(Copy.chatRunReadOnly()).scaledFont(14).foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Tokens.Space.s14).frame(minHeight: 44)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous).fill(Color(.secondarySystemBackground)))
        .padding(.horizontal, Tokens.Space.s12)
        .accessibilityElement(children: .combine)
    }
}
