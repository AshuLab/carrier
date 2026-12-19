import Testing

@testable import CarrierUI

// How much room the long part of a card over the message box (a command, a plan, the options of a question) takes before it scrolls.

@Test func theLongPartOfACardTakesAThirdOfThePaneAndNeverLessThanAFewLines() {
    #expect(cardRoom(in: 900) == 300)
    #expect(cardRoom(in: 300) == 120)
    #expect(cardRoom(in: 0) == 300, "a fixed height while the pane's is not known yet")
}
