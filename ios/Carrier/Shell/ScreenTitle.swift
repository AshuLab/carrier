import CarrierUI
import SwiftUI

extension View {
    /// The title of a tab's root page: "Sessions", "Projects" in large heavy type at the left of an inline bar, on the one row of what the page puts at the right in its own toolbar.
    /// It never collapses; the system title is kept (hidden) for the back button of the pages pushed over this one, and ours reads as the page's header.
    func screenTitle(_ title: String) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text(title).scaledFont(34, weight: .heavy).lineLimit(1).fixedSize().accessibilityAddTraits(.isHeader)
                }
                .sharedBackgroundVisibility(.hidden)
            }
    }

    /// The same, with `trailing` (a glass pill: a button, a menu) at the right of the row.
    func screenTitle<Trailing: View>(_ title: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        let pill = trailing()
        return screenTitle(title).toolbar { ToolbarItem(placement: .topBarTrailing) { pill } }
    }
}
