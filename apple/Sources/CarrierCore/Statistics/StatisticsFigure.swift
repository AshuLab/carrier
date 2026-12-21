import Foundation

/// One figure of a page of statistics (Dictation's, Usage's): what `StatisticsCards` draws as a card. The words are decided where the figure is made, so
/// that they can be tested; the card only draws them.
public struct StatisticsFigure: Equatable, Identifiable {
    public var title: String
    public var value: String
    /// The small line under the value; nil leaves the room for it, so a row of cards stays level.
    public var line: String?
    /// The one figure of a page that is tinted with the accent.
    public var highlighted = false
    /// The line says that the value is missing something (an unpriced model): it is drawn in orange.
    public var warns = false
    public var id: String { title }

    public init(title: String, value: String, line: String? = nil, highlighted: Bool = false, warns: Bool = false) {
        self.title = title
        self.value = value
        self.line = line
        self.highlighted = highlighted
        self.warns = warns
    }
}
