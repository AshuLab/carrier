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
}
