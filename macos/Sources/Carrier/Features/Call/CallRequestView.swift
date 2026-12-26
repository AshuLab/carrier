import CarrierCore
import CarrierUI
import SwiftUI

/// What the operator asks for, in the words and the shape of the call's control, over its buttons. A question has its answers in the conversation, so it leads there.
struct CallRequestView: View {
    let card: ApprovalCard
    var answering = false
    let open: () -> Void
    let answer: (_ allow: Bool) -> Void
    /// A press that was already on its way when the request appeared does not answer it.
    @State private var press = ApprovalAnswer()

    private var question: ChatQuestion? { card.questions.first }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s2) {
            HStack(spacing: Tokens.Space.s6) {
                Circle().fill(Color.attention).frame(width: 6, height: 6)
                Text(question == nil ? Copy.callsAsks() : Copy.callsAsksQuestion())
                Spacer(minLength: 0)
                if question == nil { Button(Copy.callsSeeMore(), action: open).buttonStyle(.plain) }
            }
            .scaledFont(11).foregroundStyle(.secondary).lineLimit(1)
            Text(question?.question ?? card.question).scaledFont(13).lineLimit(4).fixedSize(horizontal: false, vertical: true)
            if question == nil, let argument = card.arg {
                Text(argument).scaledFont(11, design: .monospaced).foregroundStyle(.secondary).lineLimit(3).fixedSize(horizontal: false, vertical: true).help(argument)
            }
            HStack(spacing: Tokens.Space.s6) {
                if question == nil {
                    button(Copy.callsReject(), .secondary) { answer(false) }
                    button(Copy.callsAllow(), .primary) { answer(true) }
                } else {
                    button(Copy.callsAnswer(), .primary, open)
                }
            }
            .padding(.top, Tokens.Space.s6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .disabled(answering).opacity(answering ? 0.6 : 1)
        .onAppear { press.show() }
        .id(card.approvalId)
        .accessibilityElement(children: .contain)
    }

    private func button(_ title: String, _ variant: CarrierButtonStyle.Variant, _ action: @escaping () -> Void) -> some View {
        Button { if press.takesPress(repeated: false) { action() } } label: { Text(title).frame(maxWidth: .infinity) }
            .buttonStyle(CarrierButtonStyle(variant, size: .regular, corners: .capsule))
    }
}

/// What a right click on the call offers, at rest and during one.
@MainActor func callMenu(_ call: CallController) -> [[NativeMenuItem]] {
    let conversation = NativeMenuItem(title: call.active ? Copy.callsSeeConversation() : Copy.callsSeeLast(), image: .symbol(AppIcon.messages.systemSymbolName), action: { call.showConversation() }, disabledReason: call.lastCall == nil ? Copy.callsLastNone() : nil)
    return [[conversation], [NativeMenuItem(title: Copy.callsSettings(), image: .symbol(AppIcon.settings.systemSymbolName), action: { WindowController.shared.showSettings(.calls) })]]
}
