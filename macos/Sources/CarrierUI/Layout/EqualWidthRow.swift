import SwiftUI

/// Lays its children side by side, each as wide as the widest, none apart; with `fills` they share the width it is given instead.
public struct EqualWidthRow: Layout {
    private let fills: Bool

    public init(fills: Bool = false) { self.fills = fills }
    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let ideal = (sizes.map(\.width).max() ?? 0) * CGFloat(subviews.count)
        let given = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        return CGSize(width: fills ? given ?? ideal : ideal, height: sizes.map(\.height).max() ?? 0)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.isEmpty == false else { return }
        let width = bounds.width / CGFloat(subviews.count)
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.minX + width * CGFloat(index), y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
        }
    }
}
