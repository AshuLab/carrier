import Foundation
import Testing
@testable import CarrierCore

@Test func aCodeSpanIsWhatIsBetweenBackticksWithTheBackticksInItsRange() {
    let text = "say `hola` now"
    let spans = codeSpans(in: text)
    #expect(spans.count == 1)
    #expect((text as NSString).substring(with: spans[0].range) == "`hola`")
    #expect((text as NSString).substring(with: spans[0].inner) == "hola")
}

@Test func aLongerRunOfBackticksHoldsOneInside() {
    let text = "a ``x`y`` b"
    let spans = codeSpans(in: text)
    #expect(spans.map { (text as NSString).substring(with: $0.inner) } == ["x`y"])
}

@Test func severalSpansComeInOrder() {
    let text = "`a` and `b`"
    #expect(codeSpans(in: text).map { (text as NSString).substring(with: $0.inner) } == ["a", "b"])
}

@Test(arguments: ["", "no code", "a lone ` tick", "an open `span\nover two` lines", "empty `` pair"])
func textWithoutAClosedSpanInOneLineHasNone(text: String) {
    #expect(codeSpans(in: text).isEmpty)
}
