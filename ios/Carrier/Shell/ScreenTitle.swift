import CarrierUI
import SwiftUI

extension View {
    /// The title of a tab's root page: "Sessions", "Projects" in large heavy type at the left of an inline bar, on the one row of what the page puts at the right in its own toolbar.
    /// On an iPhone the side menu's button is before it (`SideMenuItem`). It never collapses; the system title is kept (hidden) for the back button of the pages pushed over this one, and ours reads as the page's header.
    func screenTitle(_ title: String, size: CGFloat = 34) -> some View {
        modifier(ScreenTitle(title: title, size: size))
    }

    /// The same, with `trailing` (a glass pill: a button, a menu) at the right of the row.
    func screenTitle<Trailing: View>(_ title: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        let pill = trailing()
        return screenTitle(title).toolbar { ToolbarItem(placement: .topBarTrailing) { pill } }
    }
}

private struct ScreenTitle: ViewModifier {
    let title: String
    let size: CGFloat
    @Environment(\.sideMenu) private var menu

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
            .toolbar {
                SideMenuItem(menu: menu)
                ToolbarItem(placement: .topBarLeading) {
                    Text(title).scaledFont(size, weight: .heavy).lineLimit(1).fixedSize().accessibilityAddTraits(.isHeader)
                        // the bar drops what does not fit, the menu's button with it
                        .dynamicTypeSize(...DynamicTypeSize.large)
                }
                .sharedBackgroundVisibility(.hidden)
            }
    }
}

extension View {
    /// The title of a pushed page whose own header says the name: nothing in the bar while that header shows, the name once it has scrolled under it. A long name is cut and never moves the bar's buttons.
    func titleOnScroll(_ title: String) -> some View { modifier(TitleOnScroll(title: title)) }
}

private struct TitleOnScroll: ViewModifier {
    let title: String
    @State private var scrolled = false

    func body(content: Content) -> some View {
        content
            // 48 pt: by then the name in the header has gone under the bar
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 48 } action: { _, now in withAnimation(.easeOut(duration: 0.2)) { scrolled = now } }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    // empty rather than invisible: VoiceOver would read the name a second time
                    Text(scrolled ? title : "").font(.headline).lineLimit(1).contentTransition(.opacity)
                }
            }
    }
}
