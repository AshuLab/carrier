import CarrierCore
import SwiftUI

extension Color {
    /// What asks for the person's attention (approvals, questions): a dusty amber, less bright than the system orange.
    public static let attention = Color(Tokens.Attention.approval)
}

extension EnvironmentValues {
    /// The height of the conversation's pane, so what sits over the message box (an approval, a question) can leave the box room in a short window.
    @Entry public var conversationHeight: CGFloat = 0
}

/// How tall the long part of a card over the message box (a command, the options of a question) may be: a third of the pane, never less than a few lines,
/// and a fixed height while the pane's is not known yet. Over it the part scrolls, so the card never covers the box.
public func cardRoom(in paneHeight: CGFloat) -> CGFloat { paneHeight > 0 ? max(120, paneHeight / 3) : 300 }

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
