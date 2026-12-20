import XCTest

/// The round button of the tab bar: a tap opens the project picker, holding it offers the latest projects and a Scratch session (`docs/ios/servers.md`). Walked on the fixture servers (`--fixture --fixture-tab sessions`).
/// How to run it is in `ios/AGENTS.md` (UI tests).
@MainActor final class NewSessionMenuTests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-tab", "sessions"]
        app.launch()
    }

    /// The button waits for the fixture servers to answer: only then does the hold have projects to offer.
    private func hold() {
        let button = app.buttons["New session"]
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        // the latest projects come from the servers' first reads
        sleep(4)
        button.press(forDuration: 1.5)
    }

    func testATapOpensTheProjectPicker() {
        let button = app.buttons["New session"]
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        button.tap()
        XCTAssertTrue(app.navigationBars["New session"].waitForExistence(timeout: 10), "the picker is the sheet's first screen")
        XCTAssertTrue(app.staticTexts["Recent"].waitForExistence(timeout: 10))
    }

    func testHoldingItOffersTheThreeLatestProjectsAndAScratchSession() {
        hold()
        XCTAssertTrue(app.staticTexts["Start in a recent project"].waitForExistence(timeout: 5))
        // the latest worked in, each with its server, as the sheet's own picker lists them under Recent
        XCTAssertTrue(app.buttons["carrier, Mac Studio"].exists)
        XCTAssertTrue(app.buttons["api-core, Mac Studio"].exists)
        XCTAssertTrue(app.buttons["docs, Work Mac"].exists)
        XCTAssertTrue(app.buttons["Scratch session, No project"].exists)
        let held = XCTAttachment(screenshot: app.screenshot())
        held.name = "held-new-session"
        held.lifetime = .keepAlways
        add(held)
    }

    func testAProjectOfTheMenuOpensItsWriteScreenWithNoPicker() {
        hold()
        XCTAssertTrue(app.staticTexts["Start in a recent project"].waitForExistence(timeout: 5))
        app.buttons["api-core, Mac Studio"].tap()
        XCTAssertTrue(app.textFields["Message"].waitForExistence(timeout: 15), "the write screen of the project, its message box ready")
        XCTAssertTrue(app.staticTexts["What shall we do in api-core?"].exists)
    }

    func testScratchOpensTheWriteScreenOfASessionWithNoProject() {
        hold()
        XCTAssertTrue(app.buttons["Scratch session, No project"].waitForExistence(timeout: 5))
        app.buttons["Scratch session, No project"].tap()
        XCTAssertTrue(app.textFields["Message"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["A new empty folder, not a project, kept for a few days."].waitForExistence(timeout: 10))
    }
}
