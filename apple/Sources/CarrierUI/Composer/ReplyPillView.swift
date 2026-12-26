import CarrierCore
import SwiftUI

public struct ReplyPillView<Label: View, More: View>: View {
    /// Nil where there is no message box for the words to go to.
    let reply: (() -> Void)?
    let copy: () -> Void
    let more: (Label) -> More
    private let label: Label

    public var body: some View {
        HStack(spacing: Tokens.Space.s2) {
            if let reply {
                word(Copy.chatReply(), icon: .reply, action: reply)
                Divider().frame(height: 14).padding(.horizontal, Tokens.Space.s2)
            }
            word(Copy.chatCopy(), icon: .copy, action: copy)
            Divider().frame(height: 14)
            more(label)
                .buttonStyle(.carrier(.bare, corners: .capsule))
                .help(moreName).accessibilityLabel(moreName)
        }
        .padding(.horizontal, Tokens.Space.s3).padding(.vertical, Tokens.Space.s3)
        .glassSurface(flat: Color.primary.opacity(0.07), veil: 0.92, in: Capsule())
        .shadow(color: .black.opacity(0.28), radius: 10, y: 3)
        .fixedSize()
    }

    private var moreName: String { reply == nil ? Copy.chatReplyNewSession() : Copy.chatReplyMore() }

    private func word(_ title: String, icon: AppIcon, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            SwiftUI.Label(title, icon: icon).labelStyle(.titleAndIcon).scaledFont(12, weight: .medium).foregroundStyle(.primary)
                .padding(.horizontal, Tokens.Space.s10).frame(height: 26).contentShape(Capsule())
        }
        .buttonStyle(.carrier(.bare, corners: .capsule))
    }
}

public struct ReplyPillMoreGlyph: View {
    public var body: some View {
        Glyph(.dots, size: 14).foregroundStyle(.primary).frame(width: 28, height: 26).contentShape(Capsule())
    }
}

extension ReplyPillView where Label == ReplyPillMoreGlyph {
    public init(reply: (() -> Void)?, copy: @escaping () -> Void, @ViewBuilder more: @escaping (ReplyPillMoreGlyph) -> More) {
        self.reply = reply
        self.copy = copy
        self.more = more
        label = ReplyPillMoreGlyph()
    }
}
