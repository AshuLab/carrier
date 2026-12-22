import CarrierCore
import SwiftUI

/// The shape of a project's row (a tile and three lines) while the list it belongs to is being read, so the card keeps its height when the rows arrive. `variant` changes the
/// lines' lengths so several in a column do not look stamped. `compact` is the shape of a picker's row: the small tile and two lines.
public struct SkeletonRow: View {
    let variant: Int
    let compact: Bool

    public init(variant: Int = 0, compact: Bool = false) { (self.variant, self.compact) = (variant, compact) }

    public var body: some View {
        let lengths: [[CGFloat]] = [[150, 260, 190], [120, 220, 160], [170, 300, 210]]
        let line = lengths[variant % lengths.count]
        HStack(spacing: Tokens.Space.s12) {
            SkeletonBar(width: compact ? Tokens.Space.s32 : 38, height: compact ? Tokens.Space.s32 : 38, radius: Tokens.Radius.tile)
            VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                SkeletonBar(width: line[0], height: 12)
                SkeletonBar(width: line[1], height: 10)
                if compact == false { SkeletonBar(width: line[2], height: 10) }
            }
            Spacer(minLength: Tokens.Space.none)
        }
        .padding(.vertical, compact ? Tokens.Space.s8 : Tokens.Space.s10).frame(minHeight: compact ? nil : 64)
        .accessibilityHidden(true)
    }
}
