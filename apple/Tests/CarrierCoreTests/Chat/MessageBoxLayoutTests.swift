import Testing
@testable import CarrierCore

@Test func theBoxGoesToTwoRowsWhenTheTextWrapsOrBreaksALine() {
    #expect(messageBoxExpanded(was: false, text: "Fix it", wraps: false, largeText: false) == false)
    #expect(messageBoxExpanded(was: false, text: "Fix the failing test and then", wraps: true, largeText: false))
    #expect(messageBoxExpanded(was: false, text: "Fix\nit", wraps: false, largeText: false))
}

@Test func onceTwoRowsItStaysSoUntilTheTextIsEmpty() {
    #expect(messageBoxExpanded(was: true, text: "Fix", wraps: false, largeText: false))
    #expect(messageBoxExpanded(was: true, text: "", wraps: false, largeText: false) == false)
}

@Test func largeTextIsAlwaysTwoRows() {
    #expect(messageBoxExpanded(was: false, text: "", wraps: false, largeText: true))
}
