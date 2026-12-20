import CarrierCore
import SwiftUI

/// The way to one of the pages of a chat's background work (`BackgroundPage`): pushed on the sessions' stack over the chat it came from, which stays under it. It holds the conversation, which the page reads live: when the last one that ran ends the page stays and
/// its running section goes. `levels` is how many screens stand over the chat once this one is pushed, for "Back to chat" to take them all away.
struct BackgroundRoute: Hashable {
    let model: ConversationModel
    let kind: BackgroundKind
    let levels: Int

    static func == (a: Self, b: Self) -> Bool { a.model === b.model && a.kind == b.kind && a.levels == b.levels }

    func hash(into hasher: inout Hasher) {
        hasher.combine(ObjectIdentifier(model))
        hasher.combine(kind)
        hasher.combine(levels)
    }
}

/// The way to a subagent's view: the call that launched it, over the page that lists it.
struct SubagentRoute: Hashable {
    let model: ConversationModel
    let call: String
    let levels: Int

    static func == (a: Self, b: Self) -> Bool { a.model === b.model && a.call == b.call && a.levels == b.levels }

    func hash(into hasher: inout Hasher) {
        hasher.combine(ObjectIdentifier(model))
        hasher.combine(call)
        hasher.combine(levels)
    }
}

extension EnvironmentValues {
    /// Opens a page of the background work by the navigation of the sessions' stack.
    @Entry var openBackground: (BackgroundRoute) -> Void = { _ in }
    /// Opens a subagent's view by the same navigation.
    @Entry var openSubagent: (SubagentRoute) -> Void = { _ in }
    /// Takes `levels` screens off the stack: "Back to chat" of a subagent's view.
    @Entry var popScreens: (Int) -> Void = { _ in }
}
