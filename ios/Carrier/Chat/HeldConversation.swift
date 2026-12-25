import CarrierCore
import CarrierUI
import SwiftUI

/// The conversation a chat screen shows: asked for the first time the screen needs that session and kept while it is the one (a new session's screen has none until it is sent).
/// Held in a `State`, it is not made again at each pass of the parent, as a model made in the `State`'s own value would be.
@MainActor final class HeldConversation {
    private var held: OpenConversation?

    func of(_ key: SessionKey, in open: ChatHandover, make: () -> ConversationModel) -> OpenConversation {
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
    fileprivate(set) var left: Date?

    init(_ model: ConversationModel) { self.model = model }
}

/// The conversations on screen, over the narrow and the wide layout: folding an iPhone Duo or narrowing a window replaces every screen, and the new one takes the conversation of the old one with its uploads and its place.
/// On a wide screen the one left last is kept too, for Projects, Remote Hosts and Settings take its place beside the sessions and give it back.
@MainActor final class ChatHandover {
    private struct Weak { weak var value: OpenConversation? }
    private var open: [SessionKey: Weak] = [:]
    private var kept: OpenConversation?
    private static let moment: TimeInterval = 2

    func conversation(_ key: SessionKey, make: () -> ConversationModel) -> OpenConversation {
        if let there = open[key]?.value, there.model.gone == false {
            if there.screen == nil, let left = there.left, Date().timeIntervalSince(left) > Self.moment { there.model.reopened() }
            return there
        }
        open = open.filter { $0.value.value != nil }
        let made = OpenConversation(make())
        open[key] = Weak(value: made)
        return made
    }

    func leave(_ conversation: OpenConversation, wide: Bool) {
        conversation.left = Date()
        kept = wide ? conversation : nil
        // the screen of the other layout may come a moment after
        Task {
            try? await Task.sleep(for: .seconds(Self.moment))
            withExtendedLifetime(conversation) {}
        }
    }

    func discardDraft(of key: SessionKey) { open[key]?.value?.model.discardDraft() }
}

extension EnvironmentValues {
    @Entry var chatHandover: ChatHandover?
    /// The sessions are in a sidebar and the rest beside them (`RootShell`).
    @Entry var wideLayout = false
}
