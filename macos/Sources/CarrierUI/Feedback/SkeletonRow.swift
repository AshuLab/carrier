import CarrierCore
import SwiftUI

/// A bar of a skeleton: the grey a line of text or a tile will fill, with a light that sweeps over it while something loads. With Reduce Motion on it is still.
public struct SkeletonBar: View {
    let width: CGFloat?
    let height: CGFloat
    var radius: CGFloat = 5
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(width: CGFloat? = nil, height: CGFloat, radius: CGFloat = 5) { self.width = width; self.height = height; self.radius = radius }

    public var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color.secondary.opacity(0.16))
            .overlay {
                if reduceMotion == false {
                    MovingTimeline { context in
                        let p = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6 * 1.8 - 0.4
                        LinearGradient(
                            stops: [.init(color: .clear, location: 0), .init(color: Color.primary.opacity(0.12), location: 0.5), .init(color: .clear, location: 1)],
                            startPoint: UnitPoint(x: p - 0.3, y: 0.5), endPoint: UnitPoint(x: p + 0.3, y: 0.5))
                    }
                    .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                }
            }
            .frame(width: width, height: height)
            .accessibilityHidden(true)
    }
}

/// The shape of a project's row (a tile and three lines) while the list it belongs to is being read, so the card keeps its height when the rows arrive. `variant` changes the
/// lines' lengths so several in a column do not look stamped.
public struct SkeletonRow: View {
    let variant: Int

    public init(variant: Int = 0) { self.variant = variant }

    public var body: some View {
        let lengths: [[CGFloat]] = [[150, 260, 190], [120, 220, 160], [170, 300, 210]]
        let line = lengths[variant % lengths.count]
        HStack(spacing: Tokens.Space.s12) {
            SkeletonBar(width: 38, height: 38, radius: Tokens.Radius.tile)
            VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                SkeletonBar(width: line[0], height: 12)
                SkeletonBar(width: line[1], height: 10)
                SkeletonBar(width: line[2], height: 10)
            }
            Spacer(minLength: Tokens.Space.none)
        }
        .padding(.vertical, Tokens.Space.s10).frame(minHeight: 64)
        .accessibilityHidden(true)
    }
}
