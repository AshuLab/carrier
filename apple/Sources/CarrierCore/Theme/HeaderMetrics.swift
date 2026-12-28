import CoreGraphics

/// What the main window's header (`WindowHeader`) is laid out with, in every state: Cards on or off, Glass on or off, the sidebar shown or hidden, full screen. The window has
/// no native toolbar, so these are the one place that says where the header's items go; the sidebar's top row, the window's three buttons and the page below it
/// read the same numbers, and they all sit `top` from the window's top edge.
public enum HeaderMetrics {
    /// The header's height, the one the system's toolbar had.
    public static let height: CGFloat = 52
    /// From the header's left, right and top edge to its items: the same 8 pt all round, the row being 52 pt and its capsules 36 (`ToolbarPillButton.toolbarHeight`), which leaves 8 above and below.
    /// A capsule's corner (18 pt) never enters the card's corner (12 pt) from 8 pt in, so an item clears the rounded corner of the card the header is the top of.
    public static let edge: CGFloat = 8
    /// Between two items of the header.
    public static let itemGap: CGFloat = 8
    /// What the title keeps from ‹ › over an `itemGap`: words read closer to a capsule than another capsule does.
    public static let titleGap: CGFloat = 6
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

    /// How far the header's first item is from its left edge. With the sidebar shown the header starts after it and the item an `edge` in; hidden, the header starts at the window's
    /// edge (`top`) and the item clears the window's buttons and the sidebar's button.
    public static func leadingInset(sidebarShown: Bool, fullScreen: Bool) -> CGFloat {
        sidebarShown ? edge : afterSidebarToggle(fullScreen: fullScreen) - top
    }

    /// How far the header row's top is from the window's: the gap the detail column keeps, and the sidebar's top row too.
    public static let top = CGFloat(LayoutMetrics.gap)

    /// Where the window's buttons go, in points from the window's top-left: the first one's left edge (in line with the header's first item) and the line
    /// through the centre of all three (the middle of the header row).
    public static let trafficLights = (left: top + edge, centerY: top + height / 2)
}
