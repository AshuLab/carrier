import Foundation
import Testing
@testable import CarrierCore

/// A dictation of a model that gives its text at the end, stopped, on a clock that moves when the test says so.
@MainActor private func stopped(_ clock: FakeClock, _ recognizer: ScriptedRecognizer) async -> DictationSession {
    let session = DictationSession(capture: ScriptedCapture(), sleep: { try await clock.sleep($0) })
    session.start(
        recognizer: recognizer, model: recognizer.models[0], into: DictationField(owner: "box", text: { "" }, caret: { 0 }, put: { _, _, _ in })
    )
    for _ in 0..<30000 where session.state != .listening || session.modelReady == false { try? await Task.sleep(for: .milliseconds(1)) }
    session.stop()
    return session
}

@MainActor private func caption(of session: DictationSession) -> String? {
    dictationPresentation(session.state, registered: true, answerIsSlow: session.answerIsSlow, bundle: english.bundle, locale: english.locale)?.caption
}

@Test(arguments: [DictationSession.State.idle, .gettingReady, .listening, .transcribing, .cleaning])
func aBuildWithNoRecognizerDrawsNoIconInAnyState(state: DictationSession.State) {
    #expect(dictationPresentation(state, registered: false, bundle: english.bundle, locale: english.locale) == nil)
}

@MainActor @Test func theRegistryHoldsOneRecognizerPerIdAndStartsEmpty() {
    let registry = RecognizerRegistry()
    #expect(registry.recognizers.isEmpty)
    let first = ScriptedRecognizer(id: .apple), second = ScriptedRecognizer(id: .apple)
    registry.register(first)
    registry.register(ScriptedRecognizer(id: .whisper))
    registry.register(second)
    #expect(registry.recognizers.map(\.id) == [.whisper, .apple])
    #expect(registry.recognizers.last as? ScriptedRecognizer === second)
}

@Test(arguments: [DictationWidgetStyle.small, .medium, .large])
func aTextStartsAtTheTopAndOnlyFadesOnceItIsLongerThanTheBox(style: DictationWidgetStyle) throws {
    let lines = try #require(style.box).lines
    #expect(dictationTextFit(textLines: 0, boxLines: lines) == DictationTextFit(visibleLines: 0, fadesTop: false))
    #expect(dictationTextFit(textLines: 1, boxLines: lines) == DictationTextFit(visibleLines: 1, fadesTop: false))
    #expect(dictationTextFit(textLines: lines, boxLines: lines) == DictationTextFit(visibleLines: lines, fadesTop: false))
    #expect(dictationTextFit(textLines: lines + 3, boxLines: lines) == DictationTextFit(visibleLines: lines, fadesTop: true))
}

@Test(arguments: [DictationWidgetState.failed, .copied])
func theStatesThatNeedTextOrAButtonOpenThePillAsTheSmallBoxAndKeepTheChosenBox(state: DictationWidgetState) throws {
    // a text that was only copied has room for its reason over the text; a failure keeps the style's own lines
    func lines(_ style: DictationWidgetStyle) throws -> Int { try #require(style.box).lines + (state == .copied ? DictationWidgetBox.reasonLines : 0) }
    let pill = dictationWidgetLook(state, style: .pill)
    #expect(pill.box?.lines == (try lines(.small)) && pill.box?.width == DictationWidgetStyle.small.box?.width && pill.opensAsSmall && pill.icon == nil && pill.fades == false)
    let large = dictationWidgetLook(state, style: .large)
    #expect(large.box?.lines == (try lines(.large)) && large.box?.width == DictationWidgetStyle.large.box?.width && large.opensAsSmall == false)
}

@Test(arguments: [(DictationWidgetPosition.top, 748.0), (.bottom, 124.0)])
func theWidgetIsCentredUnderTheMenuBarOrAboveTheDockOfTheVisibleFrame(position: DictationWidgetPosition, y: Double) {
    // a second display to the right and above, with the Dock taking 100 points at the bottom and the menu bar 38 at the top
    let area = CGRect(x: 1440, y: 100, width: 1920, height: 762)
    let origin = dictationWidgetOrigin(size: CGSize(width: 420, height: 90), in: area, position: position)
    #expect(origin.x == 1440 + 960 - 210 && origin.y == y)
}

@Test(arguments: [DictationWidgetState.working, .listening, .cleaning, .pasted, .pastedRaw, .cancelled])
func withTheLiveTextOffTheBoxIsTheSameWidthWithTheTimeAndTheKeysAndNoLinesOfText(state: DictationWidgetState) {
    for style in [DictationWidgetStyle.small, .medium, .large] {
        let on = dictationWidgetLook(state, style: style).box!
        let off = dictationWidgetLook(state, style: style, livePreview: false).box!
        #expect(on.showsText && off.showsText == false)
        #expect(off.width == on.width && off.text == on.text)
        // the foot row alone: the box's padding and the row, as high as the box with its lines minus them
        #expect(off.height(textSize: off.text) == 52)
    }
    #expect(dictationWidgetLook(state, style: .pill, livePreview: false).box == nil)
}

@Test func aDarkThemeDrawsItsTextInTheDarkAppearanceAndTheDefaultAndTheClearGlassFollowTheSystem() {
    #expect(DictationWidgetTheme.accent.appearance == nil && DictationWidgetTheme.clear.appearance == nil)
    for theme in [DictationWidgetTheme.black, .glassDark, .glow] { #expect(theme.appearance == .dark) }
    #expect(Set(DictationWidgetTheme.allCases.map { $0.title(bundle: english.bundle, locale: english.locale) }).count == DictationWidgetTheme.allCases.count)
}

@Test func aSpotIsKeptAsTextAndOnlyAReadableOneIsKept() {
    let spot = DictationWidgetSpot(x: 0.25, fromTop: true, gap: 80)
    #expect(spot?.text == "0.25,top,80.0")
    #expect(spot.flatMap { DictationWidgetSpot(text: $0.text) } == spot)
    for bad in ["", "0.5", "0.5,left,10", "1.5,top,10", "-0.1,top,10", "0.5,top,-1", "nan,top,1", "0.5,top,inf", "a,top,1", "0.5,top,10,1"] { #expect(DictationWidgetSpot(text: bad) == nil) }
}

@Test func aWidgetLeftNearTheBottomHangsFromTheBottomAndOneNearTheTopFromTheTop() {
    let area = CGRect(x: 100, y: 50, width: 1000, height: 800)
    let low = DictationWidgetSpot(frame: CGRect(x: 300, y: 120, width: 400, height: 90), in: area)
    #expect(low.fromTop == false && low.gap == 70 && low.x == 0.4)
    let high = DictationWidgetSpot(frame: CGRect(x: 300, y: 700, width: 400, height: 90), in: area)
    #expect(high.fromTop && high.gap == 60)
}

@Test func theBoxOpensWhereItWasLeftWhateverItsSizeAndGrowsAwayFromItsEdge() {
    let area = CGRect(x: 100, y: 50, width: 1000, height: 800)
    let low = DictationWidgetSpot(x: 0.5, fromTop: false, gap: 70)!
    let high = DictationWidgetSpot(x: 0.5, fromTop: true, gap: 60)!
    // the Pill, then a taller box in the same place: the bottom stays for the first and the top for the second
    let pill = CGSize(width: 76, height: 38), box = CGSize(width: 420, height: 120)
    #expect(dictationWidgetOrigin(size: pill, in: area, position: .bottom, spot: low) == CGPoint(x: 600 - 38, y: 120))
    #expect(dictationWidgetOrigin(size: box, in: area, position: .bottom, spot: low) == CGPoint(x: 600 - 210, y: 120))
    #expect(dictationWidgetOrigin(size: pill, in: area, position: .bottom, spot: high).y == CGFloat(752))
    #expect(dictationWidgetOrigin(size: box, in: area, position: .bottom, spot: high).y == CGFloat(670))
}

