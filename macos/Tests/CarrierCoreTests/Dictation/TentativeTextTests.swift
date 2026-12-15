import Foundation
import Testing
@testable import CarrierCore

/// A dictation that begins at `caret` in `text` and hears `events`: the text, the caret and the tentative range after the last.
private func hear(_ events: [DictationEvent], in text: String, caret: Int) -> (text: String, caret: Int, range: Range<Int>?) {
    var tentative = TentativeText(caret: caret, in: text)
    var now = (text: text, caret: caret)
    for event in events { if let edit = tentative.apply(event, to: now.text, caret: now.caret) { now = (edit.text, edit.caret) } }
    return (now.text, now.caret, tentative.range)
}

@Test(arguments: [
    // an empty box
    ([DictationEvent.partial(firm: "", tentative: "hola")], "", 0, "hola", 4, 0..<4 as Range<Int>?),
    ([.partial(firm: "", tentative: "hola"), .final("hola mundo")], "", 0, "hola mundo", 10, nil),
    // the caret at the start, in the middle and at the end of text that is left alone
    ([.partial(firm: "", tentative: "hola")], "uno dos", 0, "holauno dos", 4, 0..<4),
    ([.partial(firm: "", tentative: "hola ")], "uno dos", 4, "uno hola dos", 9, 4..<9),
    ([.partial(firm: "", tentative: "hola")], "uno dos", 7, "uno dos hola", 12, 8..<12),
    ([.final("hola ")], "uno dos", 4, "uno hola dos", 9, nil),
    // a partial replaced by a longer one, and by a shorter one
    ([.partial(firm: "", tentative: "hola"), .partial(firm: "", tentative: "hola mun")], "uno dos", 4, "uno hola mundos", 12, 4..<12),
    ([.partial(firm: "", tentative: "hola mun"), .partial(firm: "", tentative: "hola")], "uno dos", 4, "uno holados", 8, 4..<8),
    // a final closes the range at the caret, and the next words open another after it
    ([.partial(firm: "", tentative: "hola"), .final("hola."), .partial(firm: "", tentative: " y")], "uno dos", 4, "uno hola. ydos", 11, 9..<11),
    // an empty final removes the partial, and one with nothing to remove writes nothing
    ([.partial(firm: "", tentative: "ruido"), .final("")], "uno dos", 4, "uno dos", 4, nil),
    ([.final("")], "", 0, "", 0, nil),
    ([.final("")], "uno dos", 7, "uno dos", 7, nil),
    // a failure writes nothing
    ([.partial(firm: "", tentative: "hola"), .failed(DictationFailure("no"))], "", 0, "hola", 4, 0..<4),
])
func theTentativeTextOnlyTouchesItsRange(events: [DictationEvent], text: String, caret: Int, expected: String, expectedCaret: Int, expectedRange: Range<Int>?) {
    let heard = hear(events, in: text, caret: caret)
    #expect(heard.text == expected)
    #expect(heard.caret == expectedCaret)
    #expect(heard.range == expectedRange)
}

/// Only the tail of the range is tentative: the firm words before it are as normal as the text around them, and the next partial replaces both.
@Test func theRangeHoldsTheFirmWordsAndTheTentativeOnesButOnlyTheTailIsTentative() {
    var tentative = TentativeText(caret: 4, in: "uno dos")
    let first = tentative.apply(.partial(firm: "hola ", tentative: "mun"), to: "uno dos", caret: 4)
    #expect(first?.text == "uno hola mundos" && tentative.range == 4..<12 && tentative.tentativeRange == 9..<12)
    // the firm words grow and the tentative ones are replaced, the range is still one
    let second = tentative.apply(.partial(firm: "hola mundo ", tentative: "cru"), to: "uno hola mundos", caret: 12)
    #expect(second?.text == "uno hola mundo crudos" && tentative.range == 4..<18 && tentative.tentativeRange == 15..<18)
    // nothing tentative: all of it is firm, and nothing is drawn as partial
    _ = tentative.apply(.partial(firm: "hola mundo cruel", tentative: ""), to: "uno hola mundo crudos", caret: 15)
    #expect(tentative.range == 4..<20 && tentative.tentativeRange == nil)
    // a final closes both, and so does keeping what is there
    _ = tentative.apply(.final("hola mundo cruel."), to: "uno hola mundo crueldos", caret: 20)
    #expect(tentative.range == nil && tentative.tentativeRange == nil)
}

@Test func anEditBeforeTheRangeMovesTheTentativeTailWithItAndOneInsideEndsTheWriting() {
    var tentative = TentativeText(caret: 4, in: "uno dos")
    _ = tentative.apply(.partial(firm: "hola ", tentative: "mun"), to: "uno dos", caret: 4)
    // the person adds two characters at the start
    _ = tentative.apply(.partial(firm: "hola mundo ", tentative: "cru"), to: "xxuno hola mundos", caret: 6)
    #expect(tentative.tentativeRange == 17..<20)
    // an edit inside it: the dictation writes no more
    #expect(tentative.apply(.partial(firm: "hola mundo cruel ", tentative: "y"), to: "xxuno holaX mundo crudos", caret: 10) == nil)
    #expect(tentative.range == nil && tentative.tentativeRange == nil)
}

