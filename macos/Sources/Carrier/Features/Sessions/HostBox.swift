import CarrierCore
import CarrierUI
import SwiftUI

/// A host's color drawn as one box around its header and everything under it (Settings › Sidebar › Host color: Whole host), as the Terminal list's Whole group does for a group. The sessions list is
/// one flat list on purpose (a row keeps its identity as it slides between groups), so the box is not a container: each line of the host draws its slice of it behind itself, the first with the
/// top corners, the last with the bottom ones, and every line but the last carries the box over the gap that follows it.
struct HostBox: Equatable {
    let color: ProjectColor
    let first: Bool
    let last: Bool

    /// The faint tint of the body; the header over it keeps its own.
    static let bodyOpacity = 0.10

    var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: first ? Tokens.Radius.card : Tokens.Space.none, bottomLeadingRadius: last ? Tokens.Radius.card : Tokens.Space.none,
            bottomTrailingRadius: last ? Tokens.Radius.card : Tokens.Space.none, topTrailingRadius: first ? Tokens.Radius.card : Tokens.Space.none
        )
    }

    /// The box behind a line, with the gap under it (`SidebarMetrics.rowGap`) in the line itself and not between lines, since a line is drawn within its own frame: inside the box the
    /// gap is tinted, and the last line is clipped to the box's corners, so a row's own fill follows them.
    @ViewBuilder func behind<Content: View>(_ content: Content) -> some View {
        let tint = color.color.opacity(Self.bodyOpacity)
        if last {
            content.background(shape.fill(tint)).clipShape(shape).padding(.bottom, SidebarMetrics.rowGap)
        } else {
            content.padding(.bottom, SidebarMetrics.rowGap).background(shape.fill(tint))
        }
    }
}

extension View {
    /// The slice of its host's box behind this line of the list, and the gap under it: the lines of this list have no space between them, each carries its own.
    @ViewBuilder func hostBox(_ box: HostBox?) -> some View {
        if let box { box.behind(self) } else { padding(.bottom, SidebarMetrics.rowGap) }
    }
}
