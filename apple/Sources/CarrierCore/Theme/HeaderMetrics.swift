import CoreGraphics

/// What the main window's header (`WindowHeader`) is laid out with, in every state: Cards on or off, Glass on or off, the sidebar shown or hidden, full screen. The window has
/// no native toolbar, so these are the one place that says where the header's items go; the sidebar's top row, the window's three buttons and the page below it
/// read the same numbers, and they all sit `top` from the window's top edge.
public enum HeaderMetrics {
    /// The header's height: one line, and what is under it close.
    public static let height: CGFloat = 44
    /// The height of its buttons, flat and round (`IconButton.large`), and of the counts beside them.
    public static let itemHeight: CGFloat = 30
    /// From the right edge to the last item, whose own fill shows only under the pointer.
    public static let edge: CGFloat = 8
    /// From the left edge to the title with the sidebar shown: words have no fill of their own, and clear the card's rounded corner by more.
    public static let titleEdge: CGFloat = 16
    /// Between two items of the header.
    public static let itemGap: CGFloat = 8
    /// What the window's three buttons (close, minimize, zoom) take at the system's pitch (14 pt each, `trafficLightsGap` apart), from the left of the first to the right of the last.
    public static let trafficLightsWidth: CGFloat = 60
    public static let trafficLightsGap: CGFloat = 9

    /// The sidebar's show/hide button (`IconButton.large`: 30 pt). It is the one item that never moves: it sits right after the window's buttons (at the top left in full screen,
    /// where there are none) whether the sidebar is shown or hidden, over the sidebar's top row or over the detail's header.
    public static let sidebarToggleWidth: CGFloat = 30

    /// Where the sidebar's button starts, from the window's left: where the window's buttons start, and after them and an `itemGap` unless the window is full screen.
    public static func sidebarToggleLeft(fullScreen: Bool) -> CGFloat {
        fullScreen ? trafficLights.left : trafficLights.left + trafficLightsWidth + itemGap
    }

    /// Where what follows the button starts, from the window's left: the logo in the sidebar's top row, and the header's first item while the sidebar is hidden.
    public static func afterSidebarToggle(fullScreen: Bool) -> CGFloat { sidebarToggleLeft(fullScreen: fullScreen) + sidebarToggleWidth + itemGap }

    /// How far the header's first item is from its left edge. With the sidebar shown the header starts after it and the title a `titleEdge` in; hidden, the header starts at the window's
    /// edge (`top`) and the item clears the window's buttons and the sidebar's button.
    public static func leadingInset(sidebarShown: Bool, fullScreen: Bool) -> CGFloat {
        sidebarShown ? titleEdge : afterSidebarToggle(fullScreen: fullScreen) - top
    }

    /// How far the header row's top is from the window's: the gap the detail column keeps, and the sidebar's top row too.
    public static let top = CGFloat(LayoutMetrics.gap)

    /// Where the window's buttons go, in points from the window's top-left: the first one's left edge and the line
    /// through the centre of all three (the middle of the header row).
    public static let trafficLights = (left: top + edge, centerY: top + height / 2)
}
