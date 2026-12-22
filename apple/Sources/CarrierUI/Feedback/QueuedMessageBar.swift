import CarrierCore
import SwiftUI

public struct QueuedMessageBar: View {
    #if os(macOS)
    private static var height: CGFloat { 36 }
    #else
    private static var height: CGFloat { 44 }
    #endif

    private let text: String
    private let edit: () -> Void
    private let sendNow: (() -> Void)?
    private let remove: () -> Void

    public init(text: String, edit: @escaping () -> Void, sendNow: (() -> Void)?, remove: @escaping () -> Void) {
        (self.text, self.edit, self.sendNow, self.remove) = (text, edit, sendNow, remove)
    }

    public var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            Glyph(.clock, size: 14).foregroundStyle(.secondary).accessibilityHidden(true)
            #if os(macOS)
            Text(Copy.chatQueued()).scaledFont(12).foregroundStyle(.secondary).accessibilityHidden(true)
            #endif
            Button(action: edit) {
                Text(text).lineLimit(1).frame(maxWidth: .infinity, minHeight: Self.height, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(Copy.chatQueued()), \(text)").accessibilityHint(Copy.chatQueuedEdit())
            .help(Copy.chatQueuedEdit())
            #if os(macOS)
            Text(Copy.chatQueuedEditKey()).scaledFont(12).foregroundStyle(.secondary).accessibilityHidden(true)
            if let sendNow {
                Button(Copy.chatQueuedSendNow(), action: sendNow).buttonStyle(.carrier(size: .small)).help(Copy.chatQueuedSendNowHelp())
            }
            IconButton(icon: .close, name: Copy.chatQueuedCancel(), action: remove)
            #else
            if let sendNow {
                Button(action: sendNow) {
                    Text(Copy.chatQueuedSendNow()).scaledFont(13, weight: .medium).padding(.horizontal, Tokens.Space.s10).frame(minHeight: 28)
                        .background(Capsule().fill(Color.primary.opacity(0.1))).frame(minHeight: Self.height).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            finger(.arrowUp, Copy.chatQueuedEdit(), edit)
            finger(.close, Copy.chatQueuedCancel(), remove)
            #endif
        }
        #if os(macOS)
        .scaledFont(12)
        .padding(.leading, Tokens.Space.s12).padding(.trailing, Tokens.Space.s6)
        #else
        .scaledFont(15)
        .padding(.leading, Tokens.Space.s14).padding(.trailing, Tokens.Space.s4)
        #endif
        .glassSurface(veil: CardGlass.veil, in: RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    #if os(iOS)
    private func finger(_ icon: AppIcon, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Glyph(icon, size: 15).foregroundStyle(.secondary).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityLabel(name)
    }
    #endif
}
