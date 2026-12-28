import CarrierCore
import SwiftUI

public struct ApprovalCardView<Argument: View>: View {
    @Environment(\.alertSurface) private var surface
    @Environment(\.conversationHeight) private var paneHeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let card: ApprovalCard
    let behind: Int
    let answering: Bool
    let offline: Bool
    let takesCommandReturn: Bool
    let answer: (String, String, [String: String]?) -> Void
    let argument: (String) -> Argument
    @Binding private var draft: ApprovalAnswer
    @State private var middleHeight: CGFloat = 0
    @State private var headHeight: CGFloat = 0
    @State private var actionsHeight: CGFloat = 0

    public init(
        card: ApprovalCard, behind: Int, draft: Binding<ApprovalAnswer>, answering: Bool, offline: Bool = false, takesCommandReturn: Bool,
        answer: @escaping (String, String, [String: String]?) -> Void, @ViewBuilder argument: @escaping (String) -> Argument
    ) {
        self.card = card
        self.behind = behind
        _draft = draft
        self.answering = answering
        self.offline = offline
        self.takesCommandReturn = takesCommandReturn
        self.answer = answer
        self.argument = argument
    }

    private var question: ChatQuestion? { card.questions.isEmpty ? nil : card.questions[card.step(of: draft)] }
    private var waiting: String? { behind > 0 ? Copy.chatApprovalMoreWaiting(count: behind) : nil }

    private var middleRoom: CGFloat { max(60, cardHeight(in: paneHeight) - headHeight - actionsHeight - Tokens.Space.s12 * 2 - Tokens.Space.s10 * 2) }

    public var body: some View {
        Group {
            if draft.minimized { line } else { full }
        }
        .modifier(ApprovalFace(surface: surface, minimized: draft.minimized))
        .disabled(answering)
        .opacity(answering ? 0.6 : 1)
        .accessibilityElement(children: .contain)
        .onAppear { draft.show() }
        .id(card.approvalId)
    }

    private var full: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            head.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headHeight = $0 }
            if card.arg != nil || question != nil {
                ScrollView {
                    Group {
                        if let question {
                            ApprovalOptions(card: card, question: question, draft: $draft, forward: forward).disabled(offline).opacity(offline ? 0.6 : 1)
                        } else if let arg = card.arg {
                            argument(arg)
                        }
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { middleHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: middleHeight > 0 ? min(middleHeight, middleRoom) : nil)
            }
            ApprovalActions(card: card, takesCommandReturn: takesCommandReturn, draft: $draft, answer: { answer(card.approvalId, $0, nil) }, back: { move { card.back(&$0) } }, forward: forward)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { actionsHeight = $0 }
                // only answering needs the server: the card still minimizes and its argument is still copied
                .disabled(offline).opacity(offline ? 0.6 : 1)
        }
        .padding(Tokens.Space.s12)
        .frame(maxWidth: .infinity, alignment: .leading)
        #if os(macOS)
        .onExitCommand { move { $0.minimized = true } }
        #endif
    }

    private var line: some View {
        let title = question?.header ?? card.question
        let button = Button {
            move { _ = $0.takesPress(repeated: strayPress) }
        } label: {
            HStack(spacing: Tokens.Space.s10) {
                mark(side: 22)
                Text(title).scaledFont(13, weight: .semibold).lineLimit(1).layoutPriority(1)
                Group {
                    if let question {
                        Text(question.question).scaledFont(13)
                    } else {
                        #if os(macOS)
                        Text(card.arg?.prefix { $0 != "\n" } ?? "").scaledFont(12, design: .monospaced)
                        #else
                        Text("")
                        #endif
                    }
                }
                .foregroundStyle(.secondary).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                if let count { Text(count).scaledFont(11).foregroundStyle(.secondary).lineLimit(1) }
                Glyph(.chevronUp, size: 12).foregroundStyle(.secondary)
            }
            .padding(.horizontal, Tokens.Space.s12)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Copy.chatApprovalShow(title: title))
        .accessibilityValue(lineValue)
        #if os(macOS)
        return button.keyboardShortcut("1", modifiers: .control)
        #else
        return button
        #endif
    }

    var lineValue: String {
        [question?.question ?? card.arg.map { String($0.prefix { $0 != "\n" }) }, count].compactMap { $0 }.joined(separator: ", ")
    }

    private var count: String? {
        question == nil ? waiting : Copy.chatQuestionCount(step: card.step(of: draft) + 1, total: card.questions.count)
    }

    private func mark(side: CGFloat) -> some View {
        Glyph(question == nil ? .exclamation : .question, size: 12, bold: true).foregroundStyle(Color.onAttention)
            .frame(width: side, height: side).background(RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous).fill(Color.attention))
            .accessibilityHidden(true)
    }

    private var head: some View {
        HStack(spacing: Tokens.Space.s10) {
            mark(side: 26)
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
            IconButton(icon: .chevronDown, name: Copy.chatApprovalMinimize(), size: .mini) { move { $0.minimized = true } }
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
    let minimized: Bool

    private func radius(_ open: CGFloat) -> CGFloat { minimized ? 22 : open }

    func body(content: Content) -> some View {
        switch surface {
        case .glass:
            content.glassSurface(.regular.tint(Color.attention.opacity(0.16)), flat: Color.attention.opacity(0.14), veil: CardGlass.veil, in: RoundedRectangle(cornerRadius: radius(Tokens.Radius.panel)))
        case .solid:
            let shape = RoundedRectangle(cornerRadius: radius(Tokens.Radius.sheet))
            content
                .background(shape.fill(Color.attention.opacity(0.12)))
                .background(shape.fill(Color.primary.opacity(0.045)))
                .background(shape.fill(Color.themeWindow))
                .overlay(shape.strokeBorder(Color.attention.opacity(0.3), lineWidth: 1))
        }
    }
}
