import CarrierCore
import CarrierUI
import SwiftUI

/// The conversation a chat screen shows: asked for the first time the screen needs that session and kept while it is the one (a new session's screen has none until it is sent).
/// Held in a `State`, it is not made again at each pass of the parent, as a model made in the `State`'s own value would be.
@MainActor final class HeldConversation {
    private var held: OpenConversation?

    func of(_ key: SessionKey, in open: OpenConversations, make: () -> ConversationModel) -> OpenConversation {
        if let held, held.model.key == key { return held }
        let made = open.conversation(key, make: make)
        held = made
        return made
    }
}

/// An open session's model with where its feed was, for the screen that takes its place when the layout changes.
@MainActor final class OpenConversation {
    let model: ConversationModel
    let opened = FeedOpened()
    let place = FeedPlace()
    /// The screen that shows it now.
    weak var screen: HeldConversation?

    init(_ model: ConversationModel) { self.model = model }
}

/// The conversations on screen, over the narrow and the wide layout: folding an iPhone Duo or narrowing a window replaces every screen, and the new one takes the conversation of the old one with its uploads and its place.
@MainActor final class OpenConversations {
    private struct Weak { weak var value: OpenConversation? }
    private var open: [SessionKey: Weak] = [:]

    func conversation(_ key: SessionKey, make: () -> ConversationModel) -> OpenConversation {
        if let there = open[key]?.value { return there }
        open = open.filter { $0.value.value != nil }
        let made = OpenConversation(make())
        open[key] = Weak(value: made)
        return made
    }

    /// Keeps it a moment after its screen leaves: the screen of the other layout may come after.
    func linger(_ conversation: OpenConversation) {
        Task {
            try? await Task.sleep(for: .seconds(2))
            withExtendedLifetime(conversation) {}
        }
    }
}

extension EnvironmentValues {
    @Entry var openConversations: OpenConversations?
    /// The sessions are in a sidebar and the rest beside them (`RootShell`).
    @Entry var wideLayout = false
}
