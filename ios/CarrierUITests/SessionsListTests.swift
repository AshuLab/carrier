import XCTest

/// The Sessions tab's own screen (`docs/ios/servers.md`, `ios/AGENTS.md`): the title on the row of the search, Snoozed and Archive as the last rows of the list, and the search opening and closing. Walked on the fixture servers.
@MainActor final class SessionsListTests: XCTestCase {
    private var app = XCUIApplication()

    private func launch(_ options: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-tab", "sessions"] + options
        app.launch()
        XCTAssertTrue(app.staticTexts["Sessions"].waitForExistence(timeout: 20))
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func row(_ title: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch }

    func testTheTitleSharesTheRowOfTheSearchAndNothingIsUnderItWithNoFilter() {
        launch()
        let title = app.staticTexts["Sessions"]
        let search = app.buttons["Search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertLessThan(abs(title.frame.midY - search.frame.midY), 12, "title and search on one row")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' active'")).firstMatch.exists, "no N active line")
        attach("sessions-short")
    }

    func testSnoozedAndArchiveAreTheLastRowsOfTheListAndScrollWithIt() {
        launch(["--fixture-many", "20"])
        let snoozed = row("Snoozed"), archive = row("Archive")
        XCTAssertFalse(snoozed.isHittable, "after the last group, not pinned on the screen")
        for _ in 0..<40 where archive.isHittable == false { app.swipeUp() }
        XCTAssertTrue(snoozed.isHittable && archive.isHittable)
        XCTAssertLessThan(snoozed.frame.maxY, archive.frame.minY + 1)
        attach("sessions-end")
        snoozed.tap()
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 5))
    }

    func testTheSearchOpensAndClosesAndTheListComesBack() {
        launch()
        app.buttons["Search"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the field opens")
        field.typeText("integration")
        XCTAssertTrue(row("Run the integration tests").waitForExistence(timeout: 5))
        attach("sessions-search")
        let clear = app.buttons["close"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5), "the glass X closes it")
        clear.tap()
        XCTAssertTrue(app.buttons["Search"].waitForExistence(timeout: 5), "the pill is back")
        XCTAssertTrue(app.staticTexts["Sessions"].exists)
    }

    func testTheLineUnderTheTitleComesOnlyWithAFilter() {
        launch()
        app.buttons["Filter"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show'")).firstMatch.tap()
        app.buttons["Needs you"].tap()
        let line = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Needs you only'")).firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 5), "what the filter keeps, under the title")
        attach("sessions-filtered")
    }
}
