import CarrierCore
import SwiftUI

/// The way to a step's whole output or diff: pushed on the sessions' stack over the chat it came from, which stays under it (the feed keeps its place and what was open).
/// Two routes are the same when they name the same step of the same conversation; `call` is the step as it was when the person tapped, for the view to show until it reads the model's.
struct StepRoute: Hashable {
    let model: ConversationModel
    /// The id of the feed's row that holds the run the step is in.
    let row: String
    let call: ToolCall

    static func == (a: Self, b: Self) -> Bool { a.model === b.model && a.row == b.row && a.call.id == b.call.id }

    func hash(into hasher: inout Hasher) {
        hasher.combine(ObjectIdentifier(model))
        hasher.combine(row)
        hasher.combine(call.id)
    }
}

extension EnvironmentValues {
    /// Opens a step's whole detail by the navigation of the sessions' stack: what "See all" in a cell of the feed does, which no `NavigationLink` reaches.
    @Entry var openStep: (StepRoute) -> Void = { _ in }
}
