import CarrierCore
import SwiftUI
#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

/// A floating glass capsule toast with a single Undo action (used when discarding drafts from the sidebar).
public struct UndoToast: View {
    let message: String
    let actionTitle: String
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(message: String, actionTitle: String, action: @escaping () -> Void) {
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        HStack(spacing: Tokens.Space.s10) {
            Text(message).scaledFont(12, weight: .medium)
            Button(actionTitle, action: action)
                .buttonStyle(.plain)
                .scaledFont(12, weight: .semibold)
                .foregroundStyle(Color.accentColor)
                #if os(iOS)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                #endif
        }
        .padding(.horizontal, Tokens.Space.s14)
        #if os(macOS)
        .padding(.vertical, Tokens.Space.s8)
        #endif
        .glassSurface(material: .ultraThinMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.16), radius: 10, y: 4)
        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        .onAppear { announce(message) }
    }

    private func announce(_ words: String) {
        #if os(macOS)
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: words])
        #elseif os(iOS)
        UIAccessibility.post(notification: .announcement, argument: words)
        #endif
    }
}
