import CarrierCore
import Foundation

/// Makes its value the first time it is asked for and keeps it: held in a `State`, it is made once while the screen lives, and not at each pass of the parent (a `State` takes its first value at every pass and keeps the first,
/// so a model made there would be made again and thrown away at every change of the list under the screen). The Mac's chat holds its model the same way.
@MainActor final class MadeOnce<Value> {
    private let make: () -> Value
    private var made: Value?

    init(_ make: @escaping () -> Value) { self.make = make }

    var value: Value {
        if let made { return made }
        let value = make()
        made = value
        return value
    }
}

/// The conversation a chat screen shows: made the first time the screen asks for that session and kept while it is the one (a new session's screen has none until it is sent).
@MainActor final class HeldConversation {
    private var held: ConversationModel?

    func of(_ key: SessionKey, make: () -> ConversationModel) -> ConversationModel {
        if let held, held.key == key { return held }
        let made = make()
        held = made
        return made
    }
}
