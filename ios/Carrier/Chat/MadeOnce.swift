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
