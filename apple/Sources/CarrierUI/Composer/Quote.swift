import CarrierCore
import SwiftUI

public struct Quote: View {
    @Environment(\.pieceTheme) private var theme
    @State private var hovering = false
    private let text: String
    private var dismiss: (() -> Void)?
    private var jump: (() -> Void)?

    public init(line text: String, dismiss: @escaping () -> Void) {
        self.text = text
        self.dismiss = dismiss
    }

    public init(sent text: String, jump: (() -> Void)? = nil) {
        self.text = text
        self.jump = jump
    }

    public var body: some View {
        if let dismiss {
            HStack(spacing: Tokens.Space.s10) {
                bar.frame(height: 16)
                Text(text.replacingOccurrences(of: "\n", with: " ")).scaledFont(12.5).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                IconButton(icon: .close, name: Copy.chatReplyDiscard(), size: .mini, action: dismiss).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Copy.chatReplyQuoted())
        } else if let jump {
            Button(action: jump) {
                words(size: 12)
                    .padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s6)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.tile).fill(theme.accent.opacity(hovering ? 0.26 : 0.14)))
                    .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.tile))
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: hovering)
            #if os(macOS)
            .pointerStyle(.link)
            #endif
            .help(Copy.chatReplyGoToQuote())
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Copy.chatReplyQuoted())
            .accessibilityValue(text)
            .accessibilityHint(Copy.chatReplyGoToQuote())
        } else {
            words(size: 13)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(Copy.chatReplyQuoted())
                .accessibilityValue(text)
        }
    }

    private var bar: some View { Capsule().fill(theme.accent).frame(width: 3) }

    private func words(size: CGFloat) -> some View {
        HStack(alignment: .top, spacing: Tokens.Space.s8) {
            bar
            Text(text).scaledFont(size).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
