import SwiftUI

extension View {
    /// The search field folds into a magnifier button.
    /// Before iOS 27.3 its close button (X) hides the keyboard and the search stays open, so the keyboard comes back in a loop: there the plain search bar is used.
    @ViewBuilder func searchMinimized() -> some View {
        if #available(iOS 27.3, *) {
            searchToolbarBehavior(.minimize).toolbar { DefaultToolbarItem(kind: .search, placement: .topBarTrailing) }
        } else {
            self
        }
    }
}
