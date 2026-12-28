import Foundation

/// The window's layout as Appearance sets it: whether the panels are cards and whether a card has a border, plus the corner radius of a card and the gap
/// between the sidebar and the panels (and between panels), which are fixed. A view reads them through `stored(in:)`, or through its own `@AppStorage` of
/// the keys and `init`.
public struct LayoutMetrics: Equatable, Sendable {
    /// Whether the panels without a sidebar are rounded cards; off, the content rests on the window's own background.
    public let cards: Bool
    /// Whether a card has a fine edge. Only a card has one: see `bordered`.
    public let border: Bool

    /// The corner of a card: 12, which with no sidebar is the corner of the macOS window, and a card with a smaller corner looks wrong against it; no setting changes it.
    public static let radius: Double = 12
    public var radius: Double { Self.radius }
    /// The room round a card and between panels; no setting changes it.
    public static let gap: Double = 8
    public var gap: Double { Self.gap }
    /// The room between the panels and the window's edges and sidebar: a card's gap, and nothing with no cards, where the page is the window's own.
    public var margin: Double { cards ? Self.gap : 0 }

    public init(cards: Bool, border: Bool) {
        self.cards = cards
        self.border = border
    }

    /// The saved layout; the defaults while none was saved.
    public static func stored(in defaults: UserDefaults = .standard) -> LayoutMetrics {
        let preferences = AppPreferences(defaults: defaults)
        return LayoutMetrics(cards: preferences.value(Preference.appearanceCards), border: preferences.value(Preference.appearanceCardBorder))
    }

    /// Whether a card draws its edge: the border means nothing without cards.
    public var bordered: Bool { cards && border }

    /// The corner radius of a shape that sits `inset` points inside a card, so its corner stays concentric with the card's; square once the inset is as large as the radius.
    public func innerRadius(inset: Double) -> Double { max(radius - inset, 0) }
}
