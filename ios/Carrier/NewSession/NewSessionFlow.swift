import CarrierCore
import CarrierUI
import SwiftUI

/// A new session's screen on a stack: the chat of its draft, and of the session once it is sent (`ChatScreen(new:)`).
struct NewChatRoute: Hashable {
    let chat: NewChat
    static func == (lhs: NewChatRoute, rhs: NewChatRoute) -> Bool { lhs.chat === rhs.chat }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(chat)) }
}

/// The branch screen of that draft, from its chip.
struct NewBranchRoute: Hashable {
    let chat: NewChat
    static func == (lhs: NewBranchRoute, rhs: NewBranchRoute) -> Bool { lhs.chat === rhs.chat }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(chat)) }
}

/// A new session starts in a sheet that asks where (`ProjectPickerView`): it opens at part of the screen, and whole for the search or a drag. What is picked goes to `picked`, and whoever presented the sheet closes it and shows the chat
/// (`RootShell` pushes a new one, `ChatScreen` moves the one it shows). From a server's page the picker offers that server alone.
struct NewSessionFlow: View {
    let picker: NewSessionPicker
    /// The color the person gave each server, by id.
    let colors: [String: HostColor]
    var current: String?
    let picked: (NewChatChoice) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var detent = Self.part

    private static let part = PresentationDetent.fraction(0.66)

    var body: some View {
        NavigationStack {
            ProjectPickerView(picker: picker, colors: colors, current: current, expanded: Binding(get: { detent == .large }, set: { if $0 { detent = .large } }), pick: picked, close: { dismiss() })
        }
        .presentationDetents([Self.part, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .onAppear { picker.query = "" }
    }
}
