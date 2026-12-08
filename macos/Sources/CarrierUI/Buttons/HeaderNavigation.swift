import CarrierCore
import SwiftUI

/// The glass capsule at the leading end of a window's header or toolbar that holds the buttons of history (‹ ›, or a subagent view's ‹ Back): as tall as the toolbar's own
/// buttons (`ToolbarPillButton.toolbarHeight`) and the buttons a little in from its ends. The main window's header and Settings' toolbar wear this one, so the two look alike;
/// in a toolbar the item that holds it hides the toolbar's own glass (`sharedBackgroundVisibility(.hidden)`), so there are not two.
public struct HeaderNavigation<Content: View>: View {
    let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .padding(.horizontal, Tokens.Space.s3)
            .frame(height: ToolbarPillButton.toolbarHeight)
            .glassSurface(in: .capsule)
    }
}
