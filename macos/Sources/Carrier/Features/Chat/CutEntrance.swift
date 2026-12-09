import SwiftUI

/// How a cut of the conversation comes in, the same for all of them: the capsule is born small at the middle and settles, and then the two lines grow out from it to
/// the sides. Only for one that happens while it is watched (`arrives`, fixed when the view is made), and not with Reduce Motion.
enum CutEntrance {
    struct Capsule: ViewModifier {
        @State private var shown: Bool
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        init(arrives: Bool) { _shown = State(initialValue: arrives == false) }

        func body(content: Content) -> some View {
            content.scaleEffect(shown || reduceMotion ? 1 : 0.35).opacity(shown || reduceMotion ? 1 : 0)
                .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { shown = true } }
        }
    }

    struct Line: ViewModifier {
        let anchor: UnitPoint
        @State private var shown: Bool
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        init(arrives: Bool, anchor: UnitPoint) {
            self.anchor = anchor
            _shown = State(initialValue: arrives == false)
        }

        func body(content: Content) -> some View {
            content.scaleEffect(x: shown || reduceMotion ? 1 : 0, y: 1, anchor: anchor).opacity(shown || reduceMotion ? 1 : 0)
                .onAppear { withAnimation(.easeOut(duration: 0.45).delay(0.3)) { shown = true } }
        }
    }
}
