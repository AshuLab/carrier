import CarrierCore
import SwiftUI

public struct ApprovalCardView<Argument: View>: View {
    @Environment(\.alertSurface) private var surface
    @Environment(\.conversationHeight) private var paneHeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let card: ApprovalCard
    let behind: Int
    let answering: Bool
    let answer: (String, String, [String: String]?) -> Void
    let argument: (String) -> Argument
    @Binding private var draft: ApprovalAnswer
    @State private var middleHeight: CGFloat = 0

    public init(
        card: ApprovalCard, behind: Int, draft: Binding<ApprovalAnswer>, answering: Bool,
        answer: @escaping (String, String, [String: String]?) -> Void, @ViewBuilder argument: @escaping (String) -> Argument
    ) {
        self.card = card
        self.behind = behind
        _draft = draft
        self.answering = answering
        self.answer = answer
        self.argument = argument
    }

    private var question: ChatQuestion? { card.questions.isEmpty ? nil : card.questions[card.step(of: draft)] }
    private var waiting: String? { behind > 0 ? Copy.chatApprovalMoreWaiting(count: behind) : nil }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            head
            if card.arg != nil || question != nil {
                ScrollView {
                    Group {
                        if let question {
                            ApprovalOptions(card: card, question: question, draft: $draft, forward: forward)
                        } else if let arg = card.arg {
                            argument(arg)
                        }
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { middleHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: middleHeight > 0 ? min(middleHeight, cardRoom(in: paneHeight)) : nil)
            }
            ApprovalActions(card: card, draft: draft, answer: { answer(card.approvalId, $0, nil) }, back: { move { card.back(&$0) } }, forward: forward)
        }
        .padding(Tokens.Space.s12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(ApprovalFace(surface: surface))
        .disabled(answering)
        .opacity(answering ? 0.6 : 1)
        .accessibilityElement(children: .contain)
        .id(card.approvalId)
    }

    private var head: some View {
        HStack(spacing: Tokens.Space.s10) {
            Glyph(question == nil ? .exclamation : .question, size: 12, bold: true).foregroundStyle(.white)
                .frame(width: 26, height: 26).background(RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous).fill(Color.attention))
            VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                Text(question?.question ?? card.question).scaledFont(14, weight: .semibold).fixedSize(horizontal: false, vertical: true)
                if let question {
                    Text([question.header, question.multiSelect ? Copy.chatQuestionChooseAny() : Copy.chatQuestionChooseOne(), waiting].compactMap { $0 }.joined(separator: " · "))
                        .scaledFont(11).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            if question == nil {
                Text(waiting ?? Copy.sessionWaitingForYou()).scaledFont(11).foregroundStyle(.secondary)
            } else {
                Text(Copy.chatQuestionCount(step: card.step(of: draft) + 1, total: card.questions.count)).scaledFont(11).foregroundStyle(.secondary)
                    .accessibilityLabel(Copy.chatQuestionProgress(step: card.step(of: draft) + 1, total: card.questions.count))
            }
        }
    }

    private func forward() {
        var answers: [String: String]?
        move { answers = card.forward(&$0) }
        if let answers { answer(card.approvalId, card.allowChoice, answers) }
    }

    private func move(_ change: (inout ApprovalAnswer) -> Void) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { change(&draft) }
    }
}

private struct ApprovalFace: ViewModifier {
    let surface: AlertSurface

    func body(content: Content) -> some View {
        switch surface {
        case .glass:
            content.glassSurface(.regular.tint(Color.attention.opacity(0.16)), flat: Color.attention.opacity(0.14), in: RoundedRectangle(cornerRadius: Tokens.Radius.panel))
        case .solid:
            let shape = RoundedRectangle(cornerRadius: Tokens.Radius.sheet)
            content
                .background(shape.fill(Color.attention.opacity(0.12)))
                .background(shape.fill(Color.primary.opacity(0.045)))
                .background(shape.fill(Color.themeWindow))
                .overlay(shape.strokeBorder(Color.attention.opacity(0.3), lineWidth: 1))
        }
    }
}
