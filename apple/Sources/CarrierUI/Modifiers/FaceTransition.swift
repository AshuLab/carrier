import SwiftUI

/// How one state of a place gives way to the next, as the faces of `CheckButton` do: it fades, rises 4 points and sharpens. With Reduce Motion it just changes.
private struct FaceStep: ViewModifier {
    let away: Bool

    func body(content: Content) -> some View { content.opacity(away ? 0 : 1).offset(y: away ? 4 : 0).blur(radius: away ? 3 : 0) }
}

extension AnyTransition {
    public static func face(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .identity : .modifier(active: FaceStep(away: true), identity: FaceStep(away: false))
    }
}
