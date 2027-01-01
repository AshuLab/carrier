import XCTest

/// The Fleet tab (`docs/ios/fleet.md`): the epics of the fixture hosts, whose engines answer from `fleet.json`, and what is said when one of them is not well (`--fixture-fleet`).
@MainActor final class FleetTests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    private func launch(_ options: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-tab", "fleet"] + options
        app.launch()
    }

    private func epic(_ title: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title + ",")).firstMatch }
    private func header(_ title: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ AND label MATCHES %@", title, ".*[0-9]$")).firstMatch }

    func testTheListJoinsTheHostsAndSaysWhoTookEachEpic() {
        launch()
        let asked = epic("Notice when the connection drops")
        XCTAssertTrue(asked.waitForExistence(timeout: 20))
        XCTAssertTrue(asked.label.contains("carrier #412") && asked.label.contains("Mac Studio"), asked.label)
        XCTAssertTrue(epic("Export reports to CSV").label.contains("Work Mac"), "the other host's, in the same list")
        XCTAssertLessThan(header("Your turn").frame.minY, header("Ready to test").frame.minY)
        XCTAssertTrue(app.tabBars.buttons["Fleet"].exists)
        XCTAssertEqual(app.tabBars.buttons["Fleet"].value as? String, "4 items", "the epics that wait")
        let queued = epic("Filter projects by label")
        for _ in 0..<4 where queued.exists == false { app.swipeUp() }
        XCTAssertTrue(queued.exists)
        XCTAssertFalse(queued.label.contains("Mac Studio") || queued.label.contains("Work Mac"), "nobody took it")
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Filter projects by label,")).count, 1)
        XCTAssertFalse(epic("Shortcut to hang up a call").exists, "Finished is folded")
        for _ in 0..<3 where header("Finished").isHittable == false { app.swipeUp() }
        header("Finished").tap()
        XCTAssertTrue(epic("Shortcut to hang up a call").waitForExistence(timeout: 5))
    }

    func testTheFilterKeepsOneHostAndTheQueue() {
        launch()
        XCTAssertTrue(epic("Export reports to CSV").waitForExistence(timeout: 20))
        app.buttons["Filter"].tap()
        app.buttons["Mac Studio"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Mac Studio only")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(epic("Notice when the connection drops").exists)
        XCTAssertFalse(epic("Export reports to CSV").exists)
        for _ in 0..<3 where epic("Filter projects by label").exists == false { app.swipeUp() }
        XCTAssertTrue(epic("Filter projects by label").exists, "the queue stays")
    }

    func testAPausedHostIsResumedFromItsNotice() {
        launch(["--fixture-fleet", "paused"])
        XCTAssertTrue(app.staticTexts["Fleet is paused on Mac Studio"].waitForExistence(timeout: 20))
        app.buttons["Resume"].tap()
        XCTAssertTrue(app.staticTexts["Fleet is paused on Mac Studio"].waitForNonExistence(timeout: 10))
    }

    func testAStoppedHostsEpicsAreLeftHalfway() {
        launch(["--fixture-fleet", "stopped"])
        XCTAssertTrue(app.staticTexts["Fleet is stopped on Work Mac"].waitForExistence(timeout: 30))
        for _ in 0..<3 where header("Left halfway").exists == false { app.swipeUp() }
        XCTAssertTrue(header("Left halfway").exists)
    }

    func testAHostThatStopsAnsweringKeepsItsEpicsWithTheirAge() {
        launch(["--fixture-host-down"])
        let asked = epic("Notice when the connection drops")
        XCTAssertTrue(asked.waitForExistence(timeout: 20))
        expectation(for: NSPredicate(format: "label CONTAINS %@", "Status from"), evaluatedWith: asked)
        waitForExpectations(timeout: 30)
    }

    func testARefusedRepositoryAndAnOldHostAreSaid() {
        launch(["--fixture-fleet", "repo"])
        XCTAssertTrue(app.staticTexts["Mac Studio can't read carrier"].waitForExistence(timeout: 20))
        launch(["--fixture-fleet", "old"])
        XCTAssertTrue(app.staticTexts["Update Carrier on Work Mac"].waitForExistence(timeout: 20))
        launch(["--fixture-fleet", "connecting"])
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Work Mac…")).firstMatch.waitForExistence(timeout: 20))
    }

    func testTheEmptyPages() {
        launch(["--fixture-fleet", "idle"])
        XCTAssertTrue(app.staticTexts["Nothing needs you"].waitForExistence(timeout: 20))
        XCTAssertTrue(epic("Logo in the menu bar").exists, "what is ready stays under it")
        launch(["--fixture-fleet", "none"])
        XCTAssertTrue(app.staticTexts["No host has Fleet yet"].waitForExistence(timeout: 20))
    }

    private func keep(_ name: String) {
        let picture = XCTAttachment(screenshot: app.screenshot())
        (picture.name, picture.lifetime) = (name, .keepAlways)
        add(picture)
    }

    private func text(_ start: String) -> XCUIElement { app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }

    func testAnEpicsPageShowsWhatItsAgentDoesAndGitHubsSide() {
        launch()
        let row = epic("Search inside a session")
        XCTAssertTrue(epic("Export reports to CSV").waitForExistence(timeout: 20))
        for _ in 0..<4 where row.exists == false || row.isHittable == false { app.swipeUp() }
        row.tap()
        XCTAssertTrue(app.navigationBars["carrier #402"].waitForExistence(timeout: 5))
        let action = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "src/list/page-")).firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 15))
        let first = action.label
        expectation(for: NSPredicate(format: "label != %@", first), evaluatedWith: action)
        waitForExpectations(timeout: 15)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Review 1")).firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "The focus is lost on the way back")).firstMatch.waitForExistence(timeout: 5), "what the review asked for")
        app.swipeUp()
        keep("review")
        app.buttons["On GitHub"].tap()
        XCTAssertTrue(app.staticTexts["Pull request"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Slices"].exists)
        keep("github")
    }

    func testAnAgentsSessionFollowsItsEndAndStaysWhereThePersonIs() {
        launch(["--fixture-epic", "402", "--fixture-epic-agent"])
        XCTAssertTrue(app.staticTexts["This session is read-only."].waitForExistence(timeout: 20))
        func lines(_ start: String) -> XCUIElementQuery {
            app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", start, start))
        }
        let newest = lines("Reading src/list/page-")
        XCTAssertTrue(newest.firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(newest.element(boundBy: newest.count - 1).isHittable, "it opens at its end")
        _ = XCTWaiter.wait(for: [expectation(description: "more lines than fit")], timeout: 10)
        XCTAssertTrue(newest.element(boundBy: newest.count - 1).isHittable, "it follows")
        XCTAssertFalse(lines("Looked at part 10").firstMatch.isHittable, "what came before is above")
        app.swipeDown(velocity: .slow)
        app.swipeDown(velocity: .slow)
        let read = lines("Looked at part 2").firstMatch
        XCTAssertTrue(read.waitForExistence(timeout: 5))
        let at = read.frame.minY
        _ = XCTWaiter.wait(for: [expectation(description: "two more lines")], timeout: 7)
        XCTAssertEqual(read.frame.minY, at, accuracy: 2, "it stays")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["carrier #402"].waitForExistence(timeout: 5))
    }

    func testAnEpicWhoseHostStopsAnsweringSaysSo() {
        launch(["--fixture-epic", "398", "--fixture-host-down"])
        XCTAssertTrue(text("Mac Studio has it and isn't answering").waitForExistence(timeout: 30))
        launch(["--fixture-epic", "402", "--fixture-fleet", "stopped"])
        XCTAssertTrue(app.staticTexts["Fleet is stopped on Work Mac"].waitForExistence(timeout: 30))
    }

    private func words(_ words: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", words, words)).firstMatch }

    private func reach(_ element: XCUIElement) {
        for _ in 0..<5 where element.isHittable == false { app.swipeUp() }
    }

    func testAnAnswerIsWrittenAndSentAndTheEpicGoesOn() {
        launch(["--fixture-epic", "412"])
        let option = app.buttons["At the top, and reading goes on"]
        XCTAssertTrue(option.waitForExistence(timeout: 30))
        reach(option)
        option.tap()
        XCTAssertTrue(option.isSelected)
        let field = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND (elementType == %d OR elementType == %d)", "Another answer, or a detail about the one you chose", XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue)).firstMatch
        reach(field)
        field.tap()
        field.typeText("Keep the button")
        XCTAssertTrue(words("Send or clear what you wrote before you resume.").waitForExistence(timeout: 5), "resuming would drop it")
        // it is still there after the page is left
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(epic("Notice when the connection drops").waitForExistence(timeout: 10))
        epic("Notice when the connection drops").tap()
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertEqual(field.value as? String, "Keep the button")
        reach(app.buttons["Send"])
        app.buttons["Send"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 15))
        let triage = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Triage")).firstMatch
        XCTAssertTrue(triage.waitForExistence(timeout: 10))
        triage.tap()
        XCTAssertTrue(words("Keep the button").waitForExistence(timeout: 10), "the answer is in the timeline")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertEqual(app.tabBars.buttons["Fleet"].value as? String, "3 items", "one less waits")
    }

    func testADisagreementIsDecidedWithOneSide() {
        launch(["--fixture-epic", "388"])
        let side = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Go with the builder")).firstMatch
        XCTAssertTrue(side.waitForExistence(timeout: 30))
        reach(side)
        side.tap()
        reach(app.buttons["Send"])
        app.buttons["Send"].tap()
        XCTAssertTrue(side.waitForNonExistence(timeout: 15))
    }

    func testAFailedEpicIsResumedOnAnotherAccount() {
        launch(["--fixture-epic", "89"])
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 30))
        reach(app.buttons["Resume"])
        app.buttons["Resume"].tap()
        XCTAssertTrue(app.navigationBars["Resume this epic?"].waitForExistence(timeout: 5))
        XCTAssertTrue(words("The epic starts again from the build").exists)
        XCTAssertTrue(words("codex").waitForExistence(timeout: 5))
        XCTAssertFalse(app.collectionViews.staticTexts["claude-work"].exists, "the one it failed on is the same account")
        words("codex").tap()
        app.navigationBars["Resume this epic?"].buttons["Resume"].tap()
        XCTAssertTrue(app.staticTexts["Retries exhausted"].waitForNonExistence(timeout: 15))
    }

    func testAnEpicWithNoQuotaWaitsForIt() {
        launch(["--fixture-epic", "407"])
        let wait = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Wait until")).firstMatch
        XCTAssertTrue(wait.waitForExistence(timeout: 30))
        reach(app.buttons["Continue"])
        XCTAssertFalse(app.buttons["Continue"].isEnabled)
        wait.tap()
        app.buttons["Continue"].tap()
        XCTAssertTrue(words("It goes on by itself.").waitForExistence(timeout: 15))
    }

    func testAHostIsPausedFromTheSheetOfHosts() {
        launch()
        XCTAssertTrue(epic("Export reports to CSV").waitForExistence(timeout: 20))
        app.buttons["Hosts with Fleet"].tap()
        let pause = app.buttons["Pause, Work Mac"]
        XCTAssertTrue(pause.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Pause, Mac Studio"].exists)
        pause.tap()
        XCTAssertTrue(app.buttons["Resume, Work Mac"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Pause, Mac Studio"].exists, "only that host")
        let shot = XCTAttachment(screenshot: app.screenshot())
        (shot.name, shot.lifetime) = ("hosts", .keepAlways)
        add(shot)
        app.buttons["Look for epics now"].tap()
        XCTAssertTrue(words("Asked GitHub for new epics.").waitForExistence(timeout: 10))
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Fleet is paused on Work Mac"].waitForExistence(timeout: 5))
    }

    func testAHostsPageOpensItsEpics() {
        launch()
        XCTAssertTrue(epic("Export reports to CSV").waitForExistence(timeout: 20))
        app.buttons["Menu"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Work Mac")).firstMatch.tap()
        let fleet = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Fleet, ")).firstMatch
        XCTAssertTrue(fleet.waitForExistence(timeout: 10))
        reach(fleet)
        keep("host")
        fleet.tap()
        XCTAssertTrue(words("Work Mac only").waitForExistence(timeout: 10))
        XCTAssertTrue(epic("Export reports to CSV").exists)
        XCTAssertFalse(epic("Notice when the connection drops").exists)
        XCTAssertTrue(app.tabBars.buttons["Fleet"].isHittable)
    }
}
