import CarrierCore
import Foundation

/// The conversation a chat screen shows: made the first time the screen asks for that session and kept while it is the one (a new session's screen has none until it is sent).
/// Held in a `State`, it is not made again at each pass of the parent, as a model made in the `State`'s own value would be.
@MainActor final class HeldConversation {
    private var held: ConversationModel?

    func of(_ key: SessionKey, make: () -> ConversationModel) -> ConversationModel {
        if let held, held.key == key { return held }
        let made = make()
        held = made
        return made
    }
}
