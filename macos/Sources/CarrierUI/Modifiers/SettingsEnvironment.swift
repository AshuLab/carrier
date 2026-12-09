import CarrierCore
import SwiftUI

extension EnvironmentValues {
    /// Whether the row the control sits in says its value is not valid.
    @Entry public var settingsInvalid = false
    /// The page being drawn and the identifier of the group a row is in, so a row knows the anchor the search finds it by (`settingsAnchor`).
    @Entry public var settingsPage: SettingsPage?
    @Entry var settingsGroup = ""
    /// The anchor the search just took the person to: its row shows itself for a moment.
    @Entry public var settingsHighlight: String?
    /// The row the search chose, while the page is being taken to it: a page that folds rows (Settings › Terminal's Fine tuning) opens what holds it.
    @Entry public var settingsTargetRow: String?
    /// The page is a native `Form`: its groups are sections and its rows are labeled content, and the page's reset goes to the toolbar.
    @Entry public var settingsForm = false
    /// How much of its card's side room a piece took with `settingsFlushSides`, for it to keep at the ends of what it scrolls.
    @Entry public var settingsFlushInset: CGFloat = 0
    /// Where a page puts what its Reset does (`SettingsPageBody`), for the window's toolbar to run after asking.
    @Entry public var settingsReset: SettingsReset?
}

extension View {
    /// No room at the sides: the view is as wide as its card, so what scrolls sideways is cut at the card's edge and not short of it. The view reads
    /// `\.settingsFlushInset` to keep that room before its first thing and after its last.
    public func settingsFlushSides() -> some View { modifier(SettingsFlushSides()) }
}

private struct SettingsFlushSides: ViewModifier {
    @Environment(\.settingsForm) private var form

    func body(content: Content) -> some View {
        // what a grouped form insets a row by, and a `SettingsTabCard` its rows
        let inset = form ? Tokens.Space.s10 : Tokens.Space.s14
        content.environment(\.settingsFlushInset, inset).padding(.horizontal, -inset)
    }
}
