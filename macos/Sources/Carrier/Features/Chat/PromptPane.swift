import SwiftUI

/// The pane that holds a message box, named so the box can tell how much room it has at its left.
enum PromptPane {
    static let space = "promptPane"
}

extension View {
    /// Names the pane the message box is in; the box measures its left room in it.
    func promptPane() -> some View { coordinateSpace(.named(PromptPane.space)) }
}
