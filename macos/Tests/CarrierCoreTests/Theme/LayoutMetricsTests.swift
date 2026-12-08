import Foundation
import Testing

@testable import CarrierCore

@Test func theRadiusAndTheGapAreFixedAndTheRadiusIsTheWindowsOwnCorner() {
    let layout = LayoutMetrics(cards: true, border: true)
    #expect(layout.radius == 12 && layout.gap == 8)
}

@Test func aBorderIsDrawnOnlyOnACard() {
    #expect(LayoutMetrics(cards: true, border: true).bordered)
    #expect(LayoutMetrics(cards: true, border: false).bordered == false)
    #expect(LayoutMetrics(cards: false, border: true).bordered == false)
}

@Test func theCornerInsideACardIsConcentricWithTheCardsAndNeverNegative() {
    let layout = LayoutMetrics(cards: true, border: true)
    #expect(layout.innerRadius(inset: 4) == 8 && layout.innerRadius(inset: 12) == 0 && layout.innerRadius(inset: 30) == 0)
}
