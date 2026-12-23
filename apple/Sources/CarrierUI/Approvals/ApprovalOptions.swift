import CarrierCore
import SwiftUI

struct ApprovalOptions: View {
    @Environment(\.pieceTheme) private var theme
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
        .modifier(ControlKey(down: $controlDown))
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
        let chosen = picked.contains(index)
        let line = Button { if draft.takesPress(repeated: strayPress) { choose(index) } } label: {
            HStack(alignment: .top, spacing: Tokens.Space.s12) {
                ZStack {
                    RoundedRectangle(cornerRadius: question.multiSelect ? Tokens.Radius.small : Tokens.Radius.tile, style: .continuous).fill(chosen ? theme.accent : Color.primary.opacity(0.09))
                    if chosen { Glyph(.check, size: 9, bold: true).foregroundStyle(.white) } else {
                        Text("\(index + 1)").scaledFont(10.5, weight: .semibold, design: .monospaced).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 18, height: 18).padding(.top, Tokens.Space.s1)
                VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                    Text(label).scaledFont(13, weight: .semibold)
                    if let detail, detail.isEmpty == false { Text(detail).scaledFont(11.5).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 0)
                #if os(macOS)
                if index < 9 {
                    Text("⌃\(index + 1)").scaledFont(11, design: .monospaced).foregroundStyle(.tertiary).opacity(hovered == index || controlDown ? 1 : 0).padding(.top, Tokens.Space.s2)
                }
                #endif
            }
            .padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fingerTall()
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.tile, style: .continuous).fill(Color.primary.opacity(hovered == index ? 0.07 : 0)))
            .overlay(alignment: .top) {
                if index > 0 { Rectangle().fill(Color.primary.opacity(hovered == index || hovered == index - 1 ? 0 : 0.1)).frame(height: 0.5).padding(.horizontal, Tokens.Space.s10) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(detail.map { "\(label). \($0)" } ?? label)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        #if os(macOS)
        return line.onHover { hovered = $0 ? index : (hovered == index ? nil : hovered) }
            .keyboardShortcut(index < 9 ? KeyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .control) : nil)
        #else
        return line
        #endif
    }
}

private struct ControlKey: ViewModifier {
    @Binding var down: Bool

    func body(content: Content) -> some View {
        #if os(macOS)
        content.onModifierKeysChanged(mask: .control) { _, now in down = now.contains(.control) }
        #else
        content
        #endif
    }
}
