import CarrierCore
import SwiftUI

struct ApprovalActions: View {
    let card: ApprovalCard
    let takesCommandReturn: Bool
    @Binding var draft: ApprovalAnswer
    let answer: (String) -> Void
    let back: () -> Void
    let forward: () -> Void

    var body: some View {
        if card.questions.isEmpty { choices } else { steps }
    }

    @ViewBuilder private var choices: some View {
        let all = Array(card.choices.enumerated())
        let column = VStack(spacing: Tokens.Space.s6) {
            ForEach(all, id: \.element.id) { choice($0.offset, $0.element, wide: true) }
        }
        #if os(macOS)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.Space.s6) {
                ForEach(all.filter { $0.element.allow == false }, id: \.element.id) { choice($0.offset, $0.element, wide: false) }
                Spacer(minLength: 0)
                ForEach(all.filter(\.element.allow).reversed(), id: \.element.id) { choice($0.offset, $0.element, wide: false) }
            }
            column
        }
        #else
        column
        #endif
    }

    private func choice(_ index: Int, _ choice: ChatChoice, wide: Bool) -> some View {
        let button = Button { if draft.takesPress(repeated: strayPress) { answer(choice.id) } } label: {
            HStack(spacing: Tokens.Space.s6) {
                Text(choice.label)
                #if os(macOS)
                if index < 9 { Text("⌃\(index + 1)").opacity(0.55) }
                #endif
            }
            .frame(maxWidth: wide ? .infinity : nil)
            .fingerTall()
        }
        .buttonStyle(CarrierButtonStyle(!choice.allow ? .ghost : index == 0 ? .primary : .secondary, size: .regular, tint: choice.allow ? nil : .red, danger: !choice.allow))
        .accessibilityLabel(choice.label)
        #if os(macOS)
        return button.keyboardShortcut(index < 9 ? KeyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .control) : nil)
        #else
        return button
        #endif
    }

    private var steps: some View {
        HStack(spacing: Tokens.Space.s6) {
            let skip = Button { if draft.takesPress(repeated: strayPress) { answer(card.declineChoice) } } label: { Text(Copy.chatQuestionSkip()).fingerTall() }
                .buttonStyle(CarrierButtonStyle(.ghost, size: .regular, tint: .red, danger: true))
            #if os(macOS)
            skip.keyboardShortcut(.escape, modifiers: .option).help(Copy.chatQuestionSkipHelp())
            #else
            skip
            #endif
            Spacer(minLength: 0)
            if card.step(of: draft) > 0 {
                Button { if draft.takesPress(repeated: strayPress) { back() } } label: { Text(Copy.chatQuestionBack()).fingerTall() }.buttonStyle(CarrierButtonStyle(.secondary, size: .regular))
            }
            if card.needsForward(draft) {
                let last = card.step(of: draft) == card.questions.count - 1
                let next = Button { if draft.takesPress(repeated: strayPress) { forward() } } label: { Text(last ? Copy.chatSend() : Copy.chatNext()).fingerTall() }
                    .buttonStyle(CarrierButtonStyle(.primary, size: .regular)).disabled(card.isComplete(draft) == false)
                #if os(macOS)
                next.keyboardShortcut(takesCommandReturn ? KeyboardShortcut(.return, modifiers: .command) : nil)
                    .help(takesCommandReturn ? (last ? Copy.chatQuestionSendHelp() : Copy.chatQuestionNextHelp()) : "")
                #else
                next
                #endif
            }
        }
    }
}
