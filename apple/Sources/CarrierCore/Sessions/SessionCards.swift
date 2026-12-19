import Foundation

/// A session's place in the sidebar's list and what it is for the person, so a change of either between two reads can be told.
public struct SessionListMark: Equatable {
    public let key: SessionKey
    public let status: SessionStatus

    public init(key: SessionKey, status: SessionStatus) {
        self.key = key
        self.status = status
    }
}

/// Which rows of the sidebar's list travel on a card (a row over the others, on an opaque card that fades once it lands) when the list is
/// drawn again.
/// The person reads the card as "this is the one that moved because of what it did", so it is only on a row that changes its place and:
/// - its status changed (it finished, it needs you, it was opened), wherever it went; or
/// - only the order changed (`sorted`): the rows that go up, which pass over the ones they overtake.
/// A row that is pushed down by another, one that comes in or one that leaves has none.
public enum SessionCards {
    /// The rows that get a card, each with how many places it moves (the one that moves most is drawn over the others).
    /// `before` and `after` are the rows in the order they are drawn, headers left out.
    public static func carded(before: [SessionListMark], after: [SessionListMark], sorted: Bool) -> [SessionKey: Int] {
        var was: [SessionKey: (place: Int, status: SessionStatus)] = [:]
        for (place, mark) in before.enumerated() where was[mark.key] == nil { was[mark.key] = (place, mark.status) }
        var carded: [SessionKey: Int] = [:]
        for (place, mark) in after.enumerated() {
            guard let old = was[mark.key], old.place != place else { continue }
            let changed = old.status != mark.status
            if changed || (sorted && place < old.place) { carded[mark.key] = abs(place - old.place) }
        }
        return carded
    }
}
