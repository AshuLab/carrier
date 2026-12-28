import XCTest

/// The taps of the iPhone's chat feed, walked on the fixture servers (`--fixture`, see `docs/ios/fixture-mode.md`): what the unit tests of `CarrierCore` cannot say, since only the app's own collection view scrolls, selects and opens.
/// Each test launches the app on one fixture session and finds what it taps by its label, as VoiceOver does; the one identifier is the feed's own (`feed`). How to run it is in `ios/AGENTS.md` (UI tests).
@MainActor final class FeedTests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
    }

    /// Launches the app on the session with that title; `options` are more fixture arguments (`--fixture-feed-up`, ...).
    private func open(_ session: String, _ options: [String] = [], waitForMessages: Bool = true) {
        app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-session", session] + options
        app.launch()
        XCTAssertTrue(feed.waitForExistence(timeout: 20), "the chat of \(session) opens")
        // its rows are in
        guard waitForMessages else { return }
        let until = Date().addingTimeInterval(15)
        while shown.isEmpty, Date() < until { usleep(200_000) }
        XCTAssertFalse(shown.isEmpty, "the chat shows its messages")
    }

    private var feed: XCUIElement { app.collectionViews["feed"] }

    /// What of the feed the person reads: the feed runs under the bar and under the foot (glass over its rows), so its frame is the whole screen.
    private var visibleFeed: CGRect {
        let top = app.navigationBars.firstMatch.frame.maxY
        let bottom = app.textFields["Message"].exists ? app.textFields["Message"].frame.minY : feed.frame.maxY
        return CGRect(x: feed.frame.minX, y: top, width: feed.frame.width, height: max(0, bottom - top))
    }

    /// A message of the feed (the person's or the agent's) by the words it holds: VoiceOver's element, whose value is its text.
    private func message(_ words: String) -> XCUIElement {
        feed.descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS %@", words)).firstMatch
    }

    /// The messages on screen, from the top, as the words they hold: the elements of the person and of the agent (VoiceOver's, by who wrote them).
    private var shown: [String] {
        feed.descendants(matching: .any).matching(NSPredicate(format: "label == 'You' OR label == 'claude'")).allElementsBoundByIndex
            .filter { $0.frame.intersects(visibleFeed) }.sorted { $0.frame.minY < $1.frame.minY }.map { $0.value as? String ?? "" }
    }

    private var pill: XCUIElement { app.buttons.matching(NSPredicate(format: "label ENDSWITH ' new'")).firstMatch }

    /// What the app copied last: pasted into the message box, since the test runs in another process and reading the pasteboard from it would ask the person.
    private func pasted() -> String {
        let box = app.textFields["Message"]
        box.tap()
        box.press(forDuration: 1.2)
        let paste = app.menuItems["Paste"].exists ? app.menuItems["Paste"] : app.buttons["Paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 5), "the box offers Paste")
        paste.tap()
        return box.value as? String ?? ""
    }

    private func scrollUp(until element: XCUIElement, swipes: Int = 12) {
        var left = swipes
        while element.exists == false || element.isHittable == false, left > 0 {
            feed.swipeDown(velocity: .fast)
            left -= 1
        }
    }

    // MARK: following the end

    func testThePillTakesThePersonToTheEnd() {
        open("Streamed in a long conversation", ["--fixture-feed-up", "4000"], waitForMessages: false)
        XCTAssertTrue(pill.waitForExistence(timeout: 30), "an answer came while the person read up")
        pill.tap()
        XCTAssertTrue(message("The end of the answer is a quote").waitForExistence(timeout: 5))
        // the pill's eased scroll is not cut short: a second later the end is still what shows
        sleep(1)
        XCTAssertTrue(message("The end of the answer is a quote").isHittable)
        XCTAssertFalse(pill.exists)
    }

    func testTheArrowTakesThePersonToTheEndWithNothingNew() {
        open("Long conversation", ["--fixture-feed-up", "3000"], waitForMessages: false)
        let arrow = app.buttons["Go to the latest message"]
        XCTAssertTrue(arrow.waitForExistence(timeout: 30), "the person is reading up")
        arrow.tap()
        sleep(2)
        XCTAssertEqual(place, 100)
        XCTAssertFalse(arrow.exists)
    }

    /// Where the feed is as its scroll bar says it: 100% at the end, 0% at the start.
    private var place: Int {
        let bar = feed.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Vertical scroll bar'")).firstMatch
        return Int((bar.value as? String ?? "").dropLast()) ?? -1
    }

    func testAStatusBarTapGoesToTheTopAndStaysThere() {
        open("Long conversation")
        XCTAssertEqual(place, 100, "the feed opens at its end")
        // the status bar is not an element on this iOS: the tap is on its place
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: 10)).tap()
        sleep(4)
        // the older rows were read on the way (the conversation grew above the person), and it is at its top and does not go back
        XCTAssertLessThan(place, 5, "the feed went to the top")
        sleep(3)
        XCTAssertLessThan(place, 5, "and stays there")
    }

    func testScrolledUpStaysPutWhileAnAnswerStreams() {
        open("Streamed in a long conversation", ["--fixture-feed-up", "3000"], waitForMessages: false)
        sleep(3)
        let anchor = try! XCTUnwrap(feed.descendants(matching: .any).matching(NSPredicate(format: "label == 'You' OR label == 'claude'")).allElementsBoundByIndex.first(where: { $0.frame.intersects(visibleFeed) }))
        let (value, top) = (anchor.value as? String ?? "", anchor.frame.minY)
        XCTAssertTrue(pill.waitForExistence(timeout: 30), "the answer came while the person was reading above it")
        sleep(3)
        let again = message(String(value.prefix(30)))
        XCTAssertTrue(again.exists && again.frame.intersects(visibleFeed))
        XCTAssertEqual(again.frame.minY, top, accuracy: 1, "the row the person reads did not move")
    }

    // MARK: what the person writes and what the agent answers

    func testALongPressOnABubbleCopiesIt() {
        open("Feed tour")
        let bubble = message("Go on.")
        XCTAssertTrue(bubble.waitForExistence(timeout: 5))
        bubble.press(forDuration: 1.2)
        // the menu's item (the buttons under the answers have no identifier, the menu's has its symbol's)
        let copy = app.buttons["doc.on.doc"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5), "the long press offers Copy")
        copy.tap()
        XCTAssertEqual(pasted(), "Go on.")
    }

    func testCopyUnderAnAnswerCopiesIt() {
        open("Feed tour")
        let copy = app.buttons.matching(identifier: "Copy message").allElementsBoundByIndex.last(where: { $0.isHittable })
        try! XCTUnwrap(copy).tap()
        XCTAssertTrue(pasted().contains("The last answer of the tour"))
    }

    func testALinkInAnAnswerIsTapped() {
        open("Feed tour")
        let answer = message("Open the spec")
        scrollUp(until: answer)
        XCTAssertTrue(answer.isHittable, "the answer with the link is on screen")
        // the link is the first words of the message: a tap on the start of its first line
        answer.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 50, dy: 14)).tap()
        let browser = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(browser.wait(for: .runningForeground, timeout: 15), "the link opens in the browser")
        app.activate()
        XCTAssertTrue(feed.waitForExistence(timeout: 10), "and the chat is where it was")
    }

    func testTheTextOfAnAnswerCanBeSelected() {
        open("Feed tour")
        let answer = message("The last answer of the tour")
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        answer.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 30, dy: 14)).doubleTap()
        let copy = app.menuItems["Copy"].exists ? app.menuItems["Copy"] : app.buttons["Copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5), "a double tap selects a word and offers Copy")
    }

    // MARK: the way out of a cut

    func testContinueOnAStoppedTurn() {
        open("Stopped turn")
        let go = app.buttons["Continue"]
        XCTAssertTrue(go.waitForExistence(timeout: 5))
        go.tap()
        XCTAssertTrue(message("Done. This is the answer of the fixture.").waitForExistence(timeout: 15), "the turn went on")
        XCTAssertFalse(go.exists)
    }

    func testTryAgainOnAFailedTurn() {
        open("Failed turn")
        let again = app.buttons["Try again"]
        XCTAssertTrue(again.waitForExistence(timeout: 5))
        again.tap()
        XCTAssertTrue(message("Done. This is the answer of the fixture.").waitForExistence(timeout: 15), "the turn was sent again")
        XCTAssertFalse(again.exists)
    }

    func testACompactionCutIsOneLineWithItsSizesUnderIt() {
        open("Context cuts")
        // the feed is at its end, with the cut of the context a few rows above it
        let capsule = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Context compacted'")).firstMatch
        scrollUp(until: capsule)
        XCTAssertTrue(capsule.waitForExistence(timeout: 10), "the compaction cut is in the feed")
        XCTAssertLessThan(capsule.frame.height, 60, "the capsule is one line")
        XCTAssertTrue(capsule.label.contains("\u{2212}94%"), "it says what it saved")
        // the decimal mark is the simulator's, a dot or a comma
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "369K \u{2192} 20[.,]9K tokens")).firstMatch.exists, "the sizes are the quiet line under it")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'summarized the earlier conversation'")).firstMatch.exists, "the paragraph is not on the phone")
    }

    // MARK: under the feed

    func testAnApprovalThatArrivesInALongConversationKeepsTheEndInView() {
        open("Approval in a long conversation", waitForMessages: false)
        let yes = app.buttons["Yes"]
        XCTAssertTrue(yes.waitForExistence(timeout: 20), "the approval arrived")
        let last = message("I need your answer before I go on.")
        XCTAssertTrue(last.isHittable, "the last message is in view")
        XCTAssertLessThanOrEqual(last.frame.maxY, yes.frame.minY, "and above the card")
    }

    func testAWaitingRunsCardOpensTheRunAnswersItAndGoesBack() {
        open("FoldCard unification")
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Check the auth migration'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10), "the run waits above the box")
        card.tap()
        let yes = app.buttons["Yes"]
        XCTAssertTrue(yes.waitForExistence(timeout: 10), "the run asks")
        sleep(1)
        yes.tap()
        XCTAssertFalse(yes.waitForExistence(timeout: 3) && yes.isHittable, "the answer went")
        let back = app.buttons["Back to chat"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        XCTAssertTrue(feed.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["FoldCard unification"].waitForExistence(timeout: 5), "the chat of the session that started it")
    }

    // MARK: the agent's work

    /// The line of a card or a step, by the words it starts with.
    private func line(_ words: String) -> XCUIElement {
        feed.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
    }

    /// What the sheet of a card draws, outside the feed.
    private func row(_ words: String, holding: String = "") -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", words, holding.isEmpty ? words : holding)).firstMatch
    }

    func testACardOpensASheetOfItsStepsAndTheFeedDoesNotMove() {
        open("Agent work")
        let run = line("Worked")
        scrollUp(until: run)
        XCTAssertTrue(run.isHittable, "the run of the subagent is on screen")
        let top = run.frame.minY
        run.tap()
        let close = app.navigationBars.buttons["Close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5), "the card opens a sheet")
        let step = row("WebSearch")
        XCTAssertTrue(step.waitForExistence(timeout: 5), "with its steps")
        sleep(1)
        let subagent = row("Explore")
        if subagent.exists {
            subagent.tap()
            sleep(2)
            app.navigationBars.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(step.waitForExistence(timeout: 5), "back on the run's steps")
        }
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        XCTAssertEqual(run.frame.minY, top, accuracy: 1, "the feed did not move")
    }

    func testAStepOfTheSheetOpensItsWholeOutputFindsInItAndGoesBack() {
        open("Step detail")
        let run = line("Changed")
        XCTAssertTrue(run.waitForExistence(timeout: 10))
        let top = run.frame.minY
        run.tap()
        let step = row("Bash", holding: "swift build")
        XCTAssertTrue(step.waitForExistence(timeout: 10), "the sheet lists the steps")
        sleep(1)
        step.tap()
        let find = app.navigationBars.buttons["Find"]
        XCTAssertTrue(find.waitForExistence(timeout: 10), "the whole output opens in the sheet")
        XCTAssertTrue(app.navigationBars.buttons["Copy all"].exists)
        sleep(1)
        find.tap()
        let words = app.textFields["Find"]
        XCTAssertTrue(words.waitForExistence(timeout: 5))
        words.typeText("e")
        let count = app.staticTexts.matching(NSPredicate(format: "label MATCHES '[0-9.,]+ of [0-9.,]+'")).firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 5), "the search counts its matches")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(step.waitForExistence(timeout: 5), "back on the steps")
        app.navigationBars.buttons["Close"].tap()
        XCTAssertTrue(step.waitForNonExistence(timeout: 5))
        XCTAssertEqual(run.frame.minY, top, accuracy: 1, "the feed is where it was")
    }

    func testARunningCardOpensASheetThatIsLive() {
        open("Step detail running")
        let run = feed.buttons.matching(NSPredicate(format: "label CONTAINS 'pnpm build'")).firstMatch
        XCTAssertTrue(run.waitForExistence(timeout: 10))
        run.tap()
        XCTAssertTrue(row("Bash", holding: "pnpm build").waitForExistence(timeout: 10))
        sleep(1)
    }

    // MARK: the box and the cards at the foot

    func testWhileATurnIsOpenAMessageIsSentHeldAndStopComesBack() {
        // this session waits for an approval: its turn is open
        open("Run the integration tests")
        let box = app.textFields["Message"]
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 20), "an empty box offers Stop while the turn is open")
        box.tap()
        box.typeText("Then run the lint")
        XCTAssertTrue(app.buttons["Queue"].waitForExistence(timeout: 5), "with words in the box the button queues")
        XCTAssertFalse(app.buttons["Stop"].exists)
        // the test types before the keyboard is up: once it is, the box has moved, and a tap made meanwhile would miss the button
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
        sleep(1)
        app.buttons["Queue"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Queued, Then run the lint"].waitForExistence(timeout: 10), "the message is held")
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 5), "the box is empty and Stop is back")
    }

    func testThePlusOffersThePickersAndAPictureIsTakenOutWithItsCross() {
        open("Feed tour", ["--fixture-attach"])
        XCTAssertTrue(app.buttons["Remove Screenshot.jpg"].waitForExistence(timeout: 10), "the pictures are in the box")
        XCTAssertTrue(app.buttons["Remove Photo.jpg"].exists)
        XCTAssertTrue(app.buttons["Remove Quarterly report.pdf"].exists, "a file that is no picture has its tile too")
        app.buttons["Remove Photo.jpg"].tap()
        XCTAssertFalse(app.buttons["Remove Photo.jpg"].waitForExistence(timeout: 3), "the cross takes the picture out")
        app.buttons["Attach"].tap()
        XCTAssertTrue(app.buttons["Photo library"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Screenshots"].exists)
        XCTAssertTrue(app.buttons["Files"].exists)
        XCTAssertFalse(app.buttons["Take photo"].exists, "the Simulator has no camera")
    }

    func testASessionWhoseServerDoesNotAnswerSaysSoInsteadOfABlankScreen() {
        app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-session", "Run the integration tests", "--fixture-chat-down"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Not on this device yet"].waitForExistence(timeout: 30), "what happened is shown")
    }

    func testEveryChoiceOfAnApprovalIsReachableAtTheLargestTextWithTheBoxInView() {
        open("Run the integration tests", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"], waitForMessages: false)
        let box = app.textFields["Message"]
        let no = app.buttons["No, and tell it what to do"]
        XCTAssertTrue(no.waitForExistence(timeout: 20))
        XCTAssertTrue(box.isHittable, "the message box is in view with the card")
        var left = 6
        while no.isHittable == false, left > 0 {
            app.buttons["Yes"].swipeUp()
            left -= 1
        }
        XCTAssertTrue(no.isHittable, "the last choice is reached by scrolling the card")
        XCTAssertTrue(box.isHittable)
    }

    func testTheLockCoverKeepsUnlockReachableInLandscape() {
        app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-lock", "--fixture-lock-hold"]
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let unlock = app.buttons["Unlock"]
        XCTAssertTrue(unlock.waitForExistence(timeout: 20))
        var left = 4
        while unlock.isHittable == false, left > 0 {
            app.swipeUp()
            left -= 1
        }
        XCTAssertTrue(unlock.isHittable, "Unlock is reached")
    }

    // MARK: the phone turns

    func testTurningThePhoneKeepsTheRowTheReaderIsOn() {
        open("Long conversation", ["--fixture-feed-up", "1500"], waitForMessages: false)
        sleep(3)
        let anchor = try! XCTUnwrap(feed.descendants(matching: .any).matching(NSPredicate(format: "label == 'You' OR label == 'claude'")).allElementsBoundByIndex.first(where: { $0.frame.intersects(visibleFeed) && $0.frame.minY >= feed.frame.minY }))
        let words = String((anchor.value as? String ?? "").prefix(24))
        XCTAssertFalse(words.isEmpty)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        sleep(3)
        let same = message(words)
        XCTAssertTrue(same.exists && same.frame.intersects(visibleFeed), "the row that was read is still on screen after turning")
        XCUIDevice.shared.orientation = .portrait
        sleep(3)
        let back = message(words)
        XCTAssertTrue(back.exists && back.frame.intersects(visibleFeed), "and after turning back")
    }

    func testTurningThePhoneAtTheEndStaysAtTheEnd() {
        open("Long conversation")
        XCTAssertEqual(place, 100)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        sleep(3)
        XCTAssertEqual(place, 100, "the feed is at its end in landscape")
        XCUIDevice.shared.orientation = .portrait
        sleep(3)
        XCTAssertEqual(place, 100, "and back")
    }

    // MARK: touch targets

    /// The target is a finger's size (44 pt), and a tap near its bottom edge hits it.
    private func tapNearItsBottomEdge(_ element: XCUIElement) {
        XCTAssertGreaterThanOrEqual(element.frame.height, 43.5, "a finger's size")
        element.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: element.frame.width / 2, dy: element.frame.height - 3)).tap()
    }

    func testContinueIsAFingerSizedTarget() {
        open("Stopped turn")
        let go = app.buttons["Continue"]
        XCTAssertTrue(go.waitForExistence(timeout: 5))
        tapNearItsBottomEdge(go)
        XCTAssertTrue(message("Done. This is the answer of the fixture.").waitForExistence(timeout: 15), "the turn went on")
    }

    /// A diagram is drawn, shows its code and comes back, and opens over the whole screen, where a pinch zooms it; one that cannot be drawn is its code.
    func testADiagramIsDrawnAndOpensLarge() {
        open("Diagrams", ["--fixture-feed-up", "900"])
        let code = app.buttons["Code"].firstMatch
        XCTAssertTrue(code.waitForExistence(timeout: 10), "the diagram is drawn")
        XCTAssertTrue(app.staticTexts["Couldn't draw it"].exists, "the one that is no diagram says so")
        XCTAssertGreaterThanOrEqual(code.frame.height, 44)
        code.tap()
        let drawing = app.buttons["Diagram"].firstMatch
        XCTAssertTrue(drawing.waitForExistence(timeout: 5), "the code shows")
        drawing.tap()
        app.buttons["Expand the diagram"].firstMatch.tap()
        let close = app.buttons["Close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5), "it opens large")
        keep("large")
        app.windows.firstMatch.pinch(withScale: 3, velocity: 2)
        keep("zoomed")
        close.tap()
        XCTAssertTrue(code.waitForExistence(timeout: 5), "the chat is back")
    }

    /// A page of the agent runs in the feed and opens over the whole screen; one the host lost says so.
    func testAPageRunsInTheFeedAndOpensLarge() {
        open("Pages")
        let button = app.webViews.buttons["Tap me"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 15), "the page is drawn")
        XCTAssertTrue(app.staticTexts["This page is no longer there"].waitForExistence(timeout: 5), "the lost one says so")
        button.tap()
        XCTAssertTrue(app.webViews.buttons["It was tapped"].waitForExistence(timeout: 5), "its scripts run")
        keep("page")
        app.webViews.links["Source"].firstMatch.press(forDuration: 1.5)
        keep("page held")
        XCTAssertTrue(app.buttons["Copy Link"].exists, "a link held is copied")
        XCTAssertFalse(app.buttons["Open Link"].exists || app.buttons["Share…"].exists || app.buttons["Add to Reading List"].exists, "and not loaded or shared unasked")
        app.buttons["Copy Link"].tap()
        app.webViews.links["Source"].firstMatch.tap()
        XCTAssertTrue(app.alerts["Open example.com?"].waitForExistence(timeout: 5), "a link says where it goes before it opens")
        XCTAssertTrue(app.staticTexts["https://example.com/sales?from=page"].exists, "with its whole address")
        keep("page link")
        app.alerts.buttons["Cancel"].tap()
        app.buttons["Expand the page, Sales"].tap()
        let close = app.buttons["Close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5), "it opens large")
        keep("page large")
        close.tap()
        XCTAssertTrue(button.waitForExistence(timeout: 5) || app.webViews.buttons["It was tapped"].exists, "the chat is back")
    }

    /// The cells are reused: a diagram left on its code is still on it after the row went off the screen and came back.
    func testADiagramKeepsItsCodeAfterItsRowWentAway() {
        open("Long conversation")
        let code = app.buttons["Code"].firstMatch
        scrollUp(until: code, swipes: 25)
        XCTAssertTrue(code.isHittable, "a diagram is on screen")
        code.tap()
        let drawing = app.buttons["Diagram"].firstMatch
        XCTAssertTrue(drawing.waitForExistence(timeout: 5), "it shows its code")
        for _ in 0..<5 { feed.swipeUp() }
        XCTAssertFalse(drawing.exists, "the row went away")
        scrollUp(until: drawing, swipes: 12)
        XCTAssertTrue(drawing.exists, "it is still on its code")
    }

    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
