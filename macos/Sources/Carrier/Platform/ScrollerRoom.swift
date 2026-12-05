import AppKit

/// The width a scroll view gives to a scroll bar that stays on screen (the system's "Show scroll bars: Always", or a mouse), and 0 for the overlay bars
/// that draw over the content. A scroll view that has one is that much narrower, so what is centred in it sits that much to the left of what is
/// centred outside it; whatever sits beside a scroll view (the message box under the conversation) takes the same room to stay under it.
enum ScrollerRoom {
    static var now: CGFloat {
        NSScroller.preferredScrollerStyle == .legacy ? NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) : 0
    }

    /// Posted when the person changes the setting or plugs in or out a mouse.
    static let changed = NSScroller.preferredScrollerStyleDidChangeNotification
}
