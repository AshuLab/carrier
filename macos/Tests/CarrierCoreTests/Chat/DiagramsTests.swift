import CarrierCore
import Foundation
import Testing

@Test func aDiagramOpensFittedAndZoomsOnlyAsFarAsItCanBeDrawn() {
    let room = CGSize(width: 800, height: 500)
    let small = diagramZoom(of: CGSize(width: 200, height: 100), in: room)
    #expect(small.fitted == 2)
    #expect(small.range == 0.25...4)
    let huge = diagramZoom(of: CGSize(width: 4_000, height: 1_000), in: room)
    #expect(huge.fitted == 0.2)
    #expect(huge.range == 0.2...2)
    let degenerate = diagramZoom(of: .zero, in: room)
    #expect(degenerate.fitted == 1)
    #expect(degenerate.range == 0.25...4)
    let emptyRoom = diagramZoom(of: CGSize(width: 200, height: 100), in: CGSize(width: 0, height: -10))
    #expect(emptyRoom.fitted == 1)
    #expect(emptyRoom.range == 0.25...4)
}
