import CarrierCore
import CarrierUI
import SwiftUI

extension EmptyStateView {
    /// The empty state `state` says: its icon, title and line, and an optional button under them.
    init(
        state: EmptyState,
        action: (title: String, run: () -> Void)? = nil,
        actionIcon: AppIcon? = nil,
        actionHelp: String? = nil,
        actionStyle: CarrierButtonStyle.Variant = .secondary,
        size: EmptyStateSize = .regular
    ) {
        self.init(icon: state.icon, title: state.title(), line: state.line(), action: action, actionIcon: actionIcon, actionHelp: actionHelp, actionStyle: actionStyle, size: size)
    }

    /// What a sidebar or a list says when `query` matches nothing in it.
    static func noResults(query: String, clear: @escaping () -> Void) -> Self {
        Self(icon: EmptyState.noResults.icon, title: EmptyState.noResults.title(), line: EmptyState.noResultsLine(for: query), action: (Copy.pieceClearSearch(), clear), size: .compact)
    }
}
