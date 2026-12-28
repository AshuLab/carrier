import CarrierCore
import SwiftUI

struct ApprovalOptions: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let card: ApprovalCard
    let question: ChatQuestion
    @Binding var draft: ApprovalAnswer
    let forward: () -> Void
    @State private var hovered: Int?
    @State private var controlDown = false
    @FocusState private var writing: Bool

    private var step: Int { card.step(of: draft) }
    private var picked: Set<Int> { draft.picked[step] ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            ForEach(0..<step, id: \.self) { at in
                Text("\(card.questions[at].header) · \(card.answerText(draft, question: at))").scaledFont(11).foregroundStyle(.tertiary).lineLimit(1).truncationMode(.tail)
                    .padding(.leading, Tokens.Space.s34)
            }
            VStack(spacing: Tokens.Space.none) {
                ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                    row(index, label: option.label, detail: option.description)
                    if let preview = option.preview, picked.contains(index) { previewBlock(preview) }
                }
                row(question.options.count, label: Copy.chatQuestionOther(), detail: nil)
            }
            .padding(.leading, Tokens.Space.s24)
            if card.pickedOther(draft) {
                TextField(Copy.chatQuestionYourAnswer(), text: $draft[own: step]).textFieldStyle(.plain).scaledFont(13).focused($writing)
                    .padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s8)
                    .fingerTall()
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.tile, style: .continuous).fill(Color.primary.opacity(0.07)))
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.tile, style: .continuous).strokeBorder(Color.primary.opacity(writing ? 0.3 : 0.12)))
                    .padding(.leading, Tokens.Space.s34).padding(.top, Tokens.Space.s4)
                    .onSubmit { if draft.takesPress(repeated: strayPress) { forward() } }
                    .accessibilityLabel(Copy.chatQuestionOwnAnswer())
            }
        }
        .controlKey(down: $controlDown)
        .onChange(of: step) { hovered = nil }
    }

    private func previewBlock(_ preview: String) -> some View {
        Text(preview).scaledFont(11, design: .monospaced).textSelection(.enabled).padding(Tokens.Space.s8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous).fill(Color.primary.opacity(0.06)))
            .padding(.leading, Tokens.Space.s40).padding(.trailing, Tokens.Space.s10).padding(.bottom, Tokens.Space.s4)
    }

    private func choose(_ index: Int) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { card.pick(index, in: &draft) }
        if index == question.options.count, card.pickedOther(draft) { writing = true }
    }

    private func row(_ index: Int, label: String, detail: String?) -> some View {
        NumberedOptionRow(
            index: index, label: label, detail: detail, chosen: picked.contains(index), several: question.multiSelect, controlDown: controlDown, hovered: $hovered
        ) { if draft.takesPress(repeated: strayPress) { choose(index) } }
    }
}

