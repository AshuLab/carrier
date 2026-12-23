import CarrierCore
import Foundation
import Testing

@Test func aPieceUnderWhatFloatsIsCoveredAndNothingFloatingCoversNothing() {
    let title = CGRect(x: 100, y: 0, width: 300, height: 34)
    #expect(isHalfCovered(title, by: CGRect(x: 0, y: 20, width: 560, height: 200)))
    #expect(isHalfCovered(title, by: CGRect(x: 0, y: 40, width: 560, height: 200)) == false)
    #expect(isHalfCovered(title, by: CGRect(x: 200, y: 10, width: 0, height: 0)) == false)
}
