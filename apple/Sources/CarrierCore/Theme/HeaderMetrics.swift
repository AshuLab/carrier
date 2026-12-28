import CoreGraphics

/// What the main window's header (`WindowHeader`) is laid out with, in every state: Cards on or off, Glass on or off, the sidebar shown or hidden, full screen. The window has
/// no native toolbar, so these are the one place that says where the header's items go; the sidebar's top row, the window's three buttons and the page below it
/// read the same numbers, and they all sit `top(cards:)` from the window's top edge.
public enum HeaderMetrics {
    /// The header's height: one line, and what is under it close.
    public static let height: CGFloat = 44
    /// The height of its glass capsules, which leaves an `edge` over and under them.
    public static let itemHeight: CGFloat = 28
    /// From its left and right edges to its first and last item.
    public static let edge: CGFloat = 8
    /// Between two items of the header.
    public static let itemGap: CGFloat = 8
    /// What the title keeps from ‹ › over an `itemGap`: words read closer to a capsule than another capsule does.
    public static let titleGap: CGFloat = 4
    /// What the window's three buttons (close, minimize, zoom) take at the system's pitch (14 pt each, `trafficLightsGap` apart), from the left of the first to the right of the last.
    public static let trafficLightsWidth: CGFloat = 60
    public static let trafficLightsGap: CGFloat = 9

    /// The sidebar's show/hide button (`IconButton.large`: 30 pt). It is the one item that never moves: it sits right after the window's buttons (at the top left in full screen,
    /// where there are none) whether the sidebar is shown or hidden, over the sidebar's top row or over the detail's header.
    public static let sidebarToggleWidth: CGFloat = 30

    /// Where the sidebar's button starts, from the window's left: where the window's buttons start, and after them and an `itemGap` unless the window is full screen.
    public static func sidebarToggleLeft(fullScreen: Bool) -> CGFloat {
        fullScreen ? trafficLightsLeft : trafficLightsLeft + trafficLightsWidth + itemGap
    }

    /// Where what follows the button starts, from the window's left: the logo in the sidebar's top row, and the header's first item while the sidebar is hidden.
    public static func afterSidebarToggle(fullScreen: Bool) -> CGFloat { sidebarToggleLeft(fullScreen: fullScreen) + sidebarToggleWidth + itemGap }

    /// How far the header's first item is from its left edge. With the sidebar shown the header starts after it and the item an `edge` in; hidden, the header starts at the window's
    /// edge (the card's margin) and the item clears the window's buttons and the sidebar's button.
    public static func leadingInset(sidebarShown: Bool, fullScreen: Bool, cards: Bool) -> CGFloat {
        sidebarShown ? edge : afterSidebarToggle(fullScreen: fullScreen) - top(cards: cards)
    }

    /// How far the header row's top is from the window's, and the sidebar's top row too: the gap over a card, and nothing with no cards.
    public static func top(cards: Bool) -> CGFloat { cards ? CGFloat(LayoutMetrics.gap) : 0 }

    /// Where the first of the window's buttons starts, from the window's left.
    public static let trafficLightsLeft = CGFloat(LayoutMetrics.gap) + edge
    /// The line through the centre of the three, from the window's top: the middle of the header row.
    public static func trafficLightsCenterY(cards: Bool) -> CGFloat { top(cards: cards) + height / 2 }
}
