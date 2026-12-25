import Foundation

/// The conversations opened last, kept so that going back to one shows it as it was at once (its rows, what was unfolded, where it was scrolled) while the host is asked what came after.
/// None of them reads anything while no view shows it.
@MainActor public final class OpenConversations {
    public static let shared = OpenConversations()
    private let limit: Int
    private var held: [(key: SessionKey, model: ConversationModel)] = []

    public init(limit: Int = 8) { self.limit = limit }

    public func model(for key: SessionKey, make: () -> ConversationModel) -> ConversationModel {
        let known = held.first { $0.key == key && $0.model.gone == false }?.model
        known?.reopened()
        let model = known ?? make()
        held.removeAll { $0.key == key }
        held.append((key, model))
        if held.count > limit { held.removeFirst(held.count - limit) }
        return model
    }
}

extension ConversationModel {
    /// The session is opened again: what it holds shows at once, and what the host said of it may be old until the next round.
    public func reopened() {
        answered = false
        switchTargetsAsked = false
        offersAsked = false
        cleared = []
        clearRefusal()
    }
}
