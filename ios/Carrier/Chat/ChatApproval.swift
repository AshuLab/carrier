import CarrierCore
import CarrierUI
import SwiftUI

extension EnvironmentValues {
    /// The height of the whole chat screen (the feed and what is under it), for what sits over the message box to know how much of it it may take.
    @Entry var chatHeight: CGFloat = 0
}

struct ChatApproval: View {
    @Bindable var model: ConversationModel
    /// The server does not answer: it cannot be answered.
    let offline: Bool
    @State private var natural: CGFloat = 0
    @Environment(\.chatHeight) private var chatHeight
    @Environment(\.dynamicTypeSize) private var typeSize

    private var room: CGFloat { chatHeight > 0 ? chatHeight * (typeSize.isAccessibilitySize ? 0.5 : 0.6) : 400 }

    var body: some View {
        let approvals = pendingApprovals(model.rows)
        if let card = approvals.first {
            ScrollView {
                ApprovalCardView(
                    card: card, behind: approvals.count - 1, draft: $model[answerDraft: card.approvalId], answering: model.isAnswering(card.approvalId), offline: offline,
                    takesCommandReturn: model.boxIsEmpty,
                    answer: { approval, choice, answers in Task { await model.answer(approval, choice: choice, answers: answers) } }
                ) { ApprovalArgumentView(text: $0) }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { natural = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: natural > 0 ? min(natural, room) : room)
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
        DockNotice(icon: .lock, title: Copy.chatRunReadOnly(), line: nil, action: (Copy.chatSubagentBackToChat(), back))
            .padding(.horizontal, Tokens.Space.s12).padding(.bottom, Tokens.Space.s6)
    }
}
