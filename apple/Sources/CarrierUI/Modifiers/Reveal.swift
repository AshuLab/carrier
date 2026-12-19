import SwiftUI

/// How the steps open: the card grows from its line and the steps stay where they are, uncovered from the top as it grows (clipped at
/// the bottom edge), instead of sliding in from above over the line.
public struct RevealLayout: Layout {
    public var progress: CGFloat
    public init(progress: CGFloat) { self.progress = progress }
    public var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let size = content.sizeThatFits(proposal)
        return CGSize(width: size.width, height: size.height * progress)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let content = subviews.first else { return }
        let size = content.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
        content.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: size.height))
    }
}

public struct Reveal: ViewModifier {
    let progress: CGFloat

    public init(progress: CGFloat) { self.progress = progress }

    public func body(content: Content) -> some View {
        // the steps fade ahead of the height (squared): folding, they are gone before the card closes over them, and opening, they come in
        // once there is room for them, so a cut-off row is never seen
        RevealLayout(progress: progress) { content }.clipped().opacity(progress * progress)
    }
}

/// Only the height of `Reveal`, for what is drawn somewhere else while it leaves.
public struct Collapse: ViewModifier {
    let progress: CGFloat

    public init(progress: CGFloat) { self.progress = progress }

    public func body(content: Content) -> some View {
        RevealLayout(progress: progress) { content }.clipped()
    }
}

extension AnyTransition {
    public static var collapse: AnyTransition { .modifier(active: Collapse(progress: 0), identity: Collapse(progress: 1)) }
    public static var reveal: AnyTransition { .modifier(active: Reveal(progress: 0), identity: Reveal(progress: 1)) }
}

/// What is under a line that folds: it grows from the line and folds back into it, with the card's height and the content's fade on one `progress`, so
/// the card never closes ahead of the rows (a removed transition view keeps its last size, and the rows hang out of a card that has already shrunk).
/// The content is in the tree only while it is open or going: a lazy feed does not draw what is folded.
public struct Unfold<Content: View>: View {
    let open: Bool
    let content: Content

    @State private var progress: CGFloat
    @State private var mounted: Bool
    /// Counts the changes of `open`: what an animation or a pass that began for an earlier one finds out of date does nothing.
    @State private var turn = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(open: Bool, @ViewBuilder content: () -> Content) {
        self.open = open
        self.content = content()
        _progress = State(initialValue: open ? 1 : 0)
        _mounted = State(initialValue: open)
    }

    public var body: some View {
        Group {
            if mounted { content.modifier(Reveal(progress: progress)) }
        }
        .onChange(of: open) { _, now in
            turn += 1
            let mine = turn
            if now {
                mounted = true
                // one pass at 0, so there is a height to grow from
                Task { @MainActor in if turn == mine { move(to: 1) } }
            } else {
                move(to: 0) { if turn == mine { mounted = false } }
            }
        }
    }

    private func move(to value: CGFloat, done: @escaping () -> Void = {}) {
        guard reduceMotion == false else { progress = value; done(); return }
        withAnimation(.smooth(duration: value == 1 ? 0.4 : 0.32)) { progress = value } completion: { done() }
    }
}
