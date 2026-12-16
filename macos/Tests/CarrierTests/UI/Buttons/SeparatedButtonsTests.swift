import Testing
@testable import CarrierUI

/// The hairline between two segments goes while the pointer is over either of them, and only then.
@MainActor @Test func theHairlinesBesideTheSegmentUnderThePointerAreHidden() {
    let pointer = PointerSegment()
    #expect([1, 2, 3].allSatisfy { pointer.hides($0) == false })
    pointer.over(1, true)
    #expect([1, 2, 3].map(pointer.hides) == [true, true, false])
    pointer.over(1, false)
    #expect([1, 2, 3].allSatisfy { pointer.hides($0) == false })
}

@MainActor @Test func aSelectedSegmentHasNoHairlineBesideIt() {
    let pointer = PointerSegment()
    pointer.select(1, true)
    #expect(pointer.hides(1) && pointer.hides(2) && pointer.hides(3) == false)
    pointer.select(1, false)
    #expect(pointer.hides(1) == false)
}
