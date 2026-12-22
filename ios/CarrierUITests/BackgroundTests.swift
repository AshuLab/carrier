import XCTest

/// The taps of a chat's background work (`docs/ios/chat.md`): the capsule in the bar, its pages and a subagent's view, walked on the fixture sessions "Background: <state>" (`--fixture-bg`). How to run it is in `ios/AGENTS.md` (UI tests).
@MainActor final class BackgroundTests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
    }

    /// Launches the app on "Background: <state>"; with `--fixture-bg-page` the page is over the chat, so the way to tell it opened is the bar.
    private func open(_ state: String, _ options: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-bg", state] + options
        app.launch()
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 20), "the chat opens")
        if options.isEmpty { XCTAssertTrue(app.textFields["Message"].waitForExistence(timeout: 20), "the chat shows its box") }
    }

    private func button(_ label: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch }

    func testTheCapsuleOpensItsPageAndStopAllLeavesTheFinishedOnesThere() {
        open("subagents")
        XCTAssertTrue(app.staticTexts["Subagents"].exists == false, "the page is not open yet")
        let segment = button("Subagents, 2 running")
        XCTAssertTrue(segment.waitForExistence(timeout: 10), "a segment for the subagents that run")
        segment.tap()
        XCTAssertTrue(app.staticTexts["Running · 2"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Finished · 3"].exists)
        app.buttons["Stop all"].tap()
        // the page stays: what ran is finished now and the running line is gone
        XCTAssertTrue(app.staticTexts["Finished · 5"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Running · 2"].exists)
        app.buttons["Clear"].tap()
        // nothing left to read: the page goes back to the chat
        XCTAssertTrue(app.textFields["Message"].waitForExistence(timeout: 5))
    }

    func testASubagentOpensReadOnlyAndBackToChatTakesTheStackAway() {
        open("subagents", ["--fixture-bg-page", "subagents"])
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Audit the feed layout")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        row.tap()
        XCTAssertTrue(app.staticTexts["Subagent work is read-only."].waitForExistence(timeout: 5))
        XCTAssertTrue(button("Stop this subagent").waitForExistence(timeout: 5), "a subagent that runs has its Stop in the capsule")
        app.buttons["Back to chat"].tap()
        XCTAssertTrue(app.textFields["Message"].waitForExistence(timeout: 5))
    }

    func testAProcessStopsFromItsRowAndMovesToEnded() {
        open("processes", ["--fixture-bg-page", "processes"])
        XCTAssertTrue(app.staticTexts["Running · 1"].waitForExistence(timeout: 15))
        app.buttons["Stop pnpm test --watch"].tap()
        XCTAssertTrue(app.staticTexts["Ended · 3"].waitForExistence(timeout: 10))
    }

    func testARunThatNeedsYouOpensInPlace() {
        open("runs")
        let segment = button("Provider runs")
        XCTAssertTrue(segment.waitForExistence(timeout: 10))
        segment.tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Check the auth migration")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        row.tap()
        XCTAssertTrue(app.buttons["Back to chat"].waitForExistence(timeout: 10), "the run opens read-only, with its way back")
    }
}
