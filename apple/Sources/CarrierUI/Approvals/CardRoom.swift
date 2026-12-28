import CarrierCore
import SwiftUI
#if os(macOS)
import AppKit
#endif

extension Color {
    /// What asks for the person's attention (approvals, questions, an epic that stopped): yellow, the same in every view.
    public static let attention = Color(Tokens.Attention.approval)
    /// A mark over a fill of `attention`: white does not read over the yellow of a dark window.
    public static let onAttention = Color(Tokens.Attention.ink)
}

extension EnvironmentValues {
    @Entry public var conversationHeight: CGFloat = 0
}

func cardHeight(in paneHeight: CGFloat) -> CGFloat { paneHeight > 0 ? min(440, paneHeight * 0.6) : 440 }

@MainActor var strayPress: Bool {
    #if os(macOS)
    NSApp.currentEvent.map { $0.type == .keyDown && $0.isARepeat || $0.type == .leftMouseUp && $0.clickCount > 1 } ?? false
    #else
    false
    #endif
}

extension View {
    /// A 44 pt square to a finger on the iPhone around what is drawn smaller; the Mac's pointer needs nothing more than the mark.
    func fingerSquare() -> some View {
        #if os(iOS) // iOS only: the least a finger hits well
        frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        #else
        self
        #endif
    }

    /// At least 44 pt tall to a finger on the iPhone, where the Mac's pointer needs nothing more than the row.
    func fingerTall() -> some View {
        #if os(iOS) // iOS only: the least a finger hits well
        frame(minHeight: 44).contentShape(Rectangle())
        #else
        self
        #endif
    }
}
