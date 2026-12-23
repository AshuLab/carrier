import CarrierCore
import SwiftUI

public struct QueuedMessageBar: View {
    #if os(macOS)
    private static let lines = 1
    private static let textPadding = Tokens.Space.none
    #else
    private static let lines = 2
    private static let textPadding = Tokens.Space.s4
    #endif
    private let text: String
    private let edit: () -> Void
    private let sendNow: (() -> Void)?
    private let remove: () -> Void
    private let offline: Bool

    public init(text: String, offline: Bool = false, edit: @escaping () -> Void, sendNow: (() -> Void)?, remove: @escaping () -> Void) {
        (self.text, self.offline, self.edit, self.sendNow, self.remove) = (text, offline, edit, sendNow, remove)
    }

    public var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            Glyph(.clock, size: 14).foregroundStyle(.secondary).accessibilityHidden(true)
            #if os(macOS)
            Text(Copy.chatQueued()).scaledFont(12).foregroundStyle(.secondary).accessibilityHidden(true)
            #endif
            Button(action: edit) {
                Text(text).lineLimit(Self.lines).multilineTextAlignment(.leading).padding(.vertical, Self.textPadding).frame(maxWidth: .infinity, minHeight: DockBar.height, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(Copy.chatQueued()), \(text)").accessibilityHint(Copy.chatQueuedEdit())
            .help(Copy.chatQueuedEdit())
            #if os(macOS)
            Text(Copy.chatQueuedEditKey()).scaledFont(12).foregroundStyle(.secondary).accessibilityHidden(true)
            if let sendNow {
                DockButton(title: Copy.chatQueuedSendNow(), action: sendNow).help(Copy.chatQueuedSendNowHelp())
            }
            IconButton(icon: .close, name: Copy.chatQueuedCancel(), action: remove)
            #else
            if let sendNow {
                DockButton(title: Copy.chatQueuedSendNow(), action: sendNow)
                    .accessibilityHint(Copy.chatQueuedSendNowHelp())
                    .disabled(offline).opacity(offline ? 0.4 : 1)
            }
            finger(.arrowUp, Copy.chatQueuedEdit(), edit)
            finger(.close, Copy.chatQueuedCancel(), remove)
            #endif
        }
        .modifier(DockBar(trailing: DockBar.buttonEdge, vertical: Tokens.Space.none))
    }

    #if os(iOS)
    private func finger(_ icon: AppIcon, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Glyph(icon, size: 15).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityLabel(name)
    }
    #endif
}
