#if os(macOS) // macOS only: it sits in the window's title bar, which drags the window (`windowDragArea`)
import CarrierCore
import SwiftUI

/// The main window's header: a row `HeaderMetrics.height` tall at the top of the detail column, in place of the system's toolbar, drawn by us over whatever the
/// page rests on (the top of the panel's card, or the window's surface with no cards) and with nothing of its own behind it. `leading` is the title,
/// which is cut and never wrapped to make room; `trailing` is what the page contributes, which keeps its size. The last item is `HeaderMetrics.edge` from its right side, the items
/// `HeaderMetrics.itemGap` apart, the first one `leadingInset` from the left (`HeaderMetrics.leadingInset`: it clears the window's buttons and the sidebar's button while the sidebar is hidden). The row is the window's
/// title bar to the hand (`windowDragArea`: drag it, double-click it as the Mac is set to) and the buttons in it are clicked as ever.
public struct WindowHeader<Leading: View, Trailing: View>: View {
    let leadingInset: CGFloat
    let leading: Leading
    let trailing: Trailing

    public init(leadingInset: CGFloat, @ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
        self.leadingInset = leadingInset
        self.leading = leading()
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(spacing: HeaderMetrics.itemGap) {
            leading
            Spacer(minLength: 0)
            trailing.fixedSize(horizontal: true, vertical: false).layoutPriority(1)
        }
        .padding(.leading, leadingInset)
        .padding(.trailing, HeaderMetrics.edge)
        .frame(height: HeaderMetrics.height)
        .windowDragArea()
    }
}
#endif
