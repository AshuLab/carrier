import CarrierCore
import Foundation
import Testing

@Test func aDiagramTooBigToLayOutAtOnceStaysCode() {
    #expect(isDrawableDiagram("flowchart TD\n  A --> B"))
    #expect(isDrawableDiagram("classDiagram\n" + String(repeating: "A <|-- B\n", count: 300)) == false)
    #expect(isDrawableDiagram("flowchart TD\n  A[" + String(repeating: "x", count: 9_000) + "]") == false)
}

@Test func aDiagramOpensFittedAndZoomsOnlyAsFarAsItCanBeDrawn() {
    let room = CGSize(width: 800, height: 500)
    let small = diagramZoom(of: CGSize(width: 200, height: 100), in: room)
    #expect(small.fitted == 2)
    #expect(small.range == 0.25...4)
    let huge = diagramZoom(of: CGSize(width: 4_000, height: 1_000), in: room)
    #expect(huge.fitted == 0.2)
    #expect(huge.range == 0.2...2)
}
