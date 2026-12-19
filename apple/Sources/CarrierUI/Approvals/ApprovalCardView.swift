import CarrierCore
import SwiftUI

/// An approval waiting for the person, over the message box in glass tinted with the attention orange: the question, the tool's argument
/// (drawn by the caller: the Mac's code block, the iPhone's own) and one numbered line per choice the provider listed, in its order. The first is the one to press (it wears the accent),
/// a choice that does not allow turns red under the pointer, and ⌥1, ⌥2… answer from the keyboard (a plain digit would be a character
/// of the message being written). With more than one waiting, the others come after this one is answered. A card that is not `answerable` (a run's, on the
/// iPhone) shows the choices dimmed and takes none of them. A plan is this same card with its text as the argument.
public struct ApprovalCardView<Argument: View>: View {
    @Environment(\.pieceTheme) private var theme
    @Environment(\.alertSurface) private var surface
    let card: ApprovalCard
    /// How many more approvals wait behind this one.
    let behind: Int
    let answerable: Bool
    let answer: (String, String) -> Void
    let argument: (String) -> Argument
    @State private var hovered: String?
    /// The height the tool's argument wants, to cap it (and scroll) when it would push the message box out of a short window.
    @State private var argHeight: CGFloat = 0
    @Environment(\.conversationHeight) private var paneHeight

    public init(card: ApprovalCard, behind: Int, answerable: Bool = true, answer: @escaping (String, String) -> Void, @ViewBuilder argument: @escaping (String) -> Argument) {
        self.card = card
        self.behind = behind
        self.answerable = answerable
        self.answer = answer
        self.argument = argument
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            HStack(spacing: Tokens.Space.s10) {
                Glyph(.exclamation, size: 12, bold: true).foregroundStyle(.white)
                    .frame(width: 26, height: 26).background(RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous).fill(Color.attention))
                Text(card.question).scaledFont(14, weight: .semibold)
                Spacer(minLength: 0)
                Text(behind > 0 ? Copy.chatApprovalMoreWaiting(count: behind) : Copy.sessionWaitingForYou()).scaledFont(11).foregroundStyle(.secondary)
            }
            if let arg = card.arg {
                ScrollView { argument(arg).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { argHeight = $0 } }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(height: argHeight > 0 ? min(argHeight, cardRoom(in: paneHeight)) : nil)
            }
            VStack(spacing: Tokens.Space.s2) {
                ForEach(Array(card.choices.enumerated()), id: \.element.id) { index, choice in row(index, choice) }
            }
            .opacity(answerable ? 1 : 0.5)
        }
        .padding(Tokens.Space.s14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(ApprovalFace(surface: surface))
        .accessibilityElement(children: .contain)
    }

    private func row(_ index: Int, _ choice: ChatChoice) -> some View {
        let first = index == 0
        let line = Button { answer(card.approvalId, choice.id) } label: {
            HStack(spacing: Tokens.Space.s10) {
                badge(index, choice, first: first)
                    .frame(width: 20, height: 20)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.small, style: .continuous).fill(first ? theme.accent : Color.secondary.opacity(0.18)))
                Text(choice.label).scaledFont(13, weight: .medium).foregroundStyle(choice.allow ? Color.primary : Color.red)
                Spacer(minLength: 0)
                #if os(macOS) // macOS only: the hint of the keyboard shortcut below
                if index < 9 { Text("⌥\(index + 1)").scaledFont(11).foregroundStyle(.tertiary) }
                #endif
            }
            .padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fingerTall()
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.tile, style: .continuous).fill(fill(choice, first: first)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(answerable == false)
        .accessibilityLabel(choice.label)
        #if os(macOS) // macOS only: the pointer's hover, and ⌥1, ⌥2… from the keyboard
        let hovering = line.onHover { hovered = $0 ? choice.id : (hovered == choice.id ? nil : hovered) }
        return index < 9 ? AnyView(hovering.keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .option)) : AnyView(hovering)
        #else
        return line
        #endif
    }

    /// The Mac numbers the choices for its ⌥ shortcuts; the phone says what each does: a check allows, a cross does not.
    @ViewBuilder private func badge(_ index: Int, _ choice: ChatChoice, first: Bool) -> some View {
        let ink = first ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary)
        #if os(macOS) // macOS only: the number is the shortcut's
        Text("\(index + 1)").scaledFont(11, weight: .semibold, design: .monospaced).foregroundStyle(ink)
        #else
        Glyph(choice.allow ? .check : .close, size: 10, bold: true).foregroundStyle(ink)
        #endif
    }

    private func fill(_ choice: ChatChoice, first: Bool) -> Color {
        if hovered == choice.id { return choice.allow ? Color.primary.opacity(0.1) : Color.red.opacity(0.16) }
        return first ? Color.primary.opacity(0.06) : .clear
    }
}

/// The card's face: the glass of the conversation's cards (tinted with the attention color) where the alerts are glass, a flat tinted card where they are solid (the iPhone's).
private struct ApprovalFace: ViewModifier {
    let surface: AlertSurface

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Tokens.Radius.sheet) }

    func body(content: Content) -> some View {
        switch surface {
        case .glass:
            content.glassSurface(.regular.tint(Color.attention.opacity(0.16)), flat: Color.attention.opacity(0.14), in: shape)
        case .solid:
            content
                .background(shape.fill(Color.attention.opacity(0.12)))
                .background(shape.fill(Color.primary.opacity(0.045)))
                .background(shape.fill(Color.themeWindow))
                .overlay(shape.strokeBorder(Color.attention.opacity(0.3), lineWidth: 1))
        }
    }
}
