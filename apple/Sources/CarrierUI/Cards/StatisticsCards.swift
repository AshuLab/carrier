import CarrierCore
import SwiftUI

/// The figures of a page of statistics as cards, with no container behind them: four in a row while each has the room its longest title and value
/// need (equal shares, at the person's text size), two by two when the window is narrow. Eight figures are two rows of four. Put it outside a
/// section's container (`SettingsGroup(card: false)`). One figure may be `highlighted` (tinted with the accent) and a line may `warns` (orange).
public struct StatisticsCards: View {
    let figures: [StatisticsFigure]
    @State private var width = CGFloat.infinity
    @Environment(\.textScale) private var textScale

    public init(_ figures: [StatisticsFigure]) { self.figures = figures }

    public var body: some View {
        let perRow = width >= 4 * 130 * CGFloat(textScale.percent) / 100 + 30 ? 4 : 2
        let rows = stride(from: 0, to: figures.count, by: perRow).map { Array(figures[$0..<min($0 + perRow, figures.count)]) }
        VStack(spacing: Tokens.Space.s10) {
            ForEach(rows.indices, id: \.self) { row in
                HStack(alignment: .top, spacing: Tokens.Space.s10) {
                    ForEach(rows[row]) { StatisticsCard(figure: $0) }
                    // a last row with fewer than the others keeps the width of a card
                    ForEach(0..<(perRow - rows[row].count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity) }
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .padding(.vertical, Tokens.Space.s4)
    }
}

private struct StatisticsCard: View {
    let figure: StatisticsFigure

    var body: some View {
        let face = VStack(alignment: .leading, spacing: Tokens.Space.s3) {
            Text(figure.title).sectionLabel().lineLimit(1)
            Text(figure.value).scaledFont(24, weight: .bold).foregroundStyle(.primary).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(figure.line ?? " ").scaledFont(10).foregroundStyle(figure.warns ? Color.orange : Color.secondary)
        }
        // every card is as tall as the tallest, whatever each one wraps
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(.horizontal, Tokens.Space.s14).padding(.vertical, Tokens.Space.s12)
        Group {
            if figure.highlighted { face.background(RoundedRectangle(cornerRadius: Tokens.Radius.roomy).fill(.tint.opacity(0.14))) } else { face.settingsCard() }
        }
        .accessibilityElement(children: .combine)
    }
}
