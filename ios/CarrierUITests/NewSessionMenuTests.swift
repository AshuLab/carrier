import XCTest

/// The round button of the tab bar: a tap opens the project picker on a sheet of part of the screen (a Scratch session, the recent projects and All projects, which opens the rest) (`docs/ios/servers.md`). Walked on the fixture servers (`--fixture --fixture-tab sessions`).
/// How to run it is in `ios/AGENTS.md` (UI tests).
@MainActor final class NewSessionMenuTests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-tab", "sessions"]
        app.launch()
    }

    private func openPicker() {
        let button = app.buttons["New session"]
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        button.tap()
        XCTAssertTrue(app.navigationBars["New session"].waitForExistence(timeout: 10), "the picker is the sheet's first screen")
    }

    func testATapOpensTheProjectPickerAndTheTabStays() {
        openPicker()
        XCTAssertTrue(app.staticTexts["Recent"].waitForExistence(timeout: 10))
        app.buttons["Close"].tap()
        XCTAssertTrue(app.staticTexts["Sessions"].waitForExistence(timeout: 5), "the round button is never the selected tab")
    }

    func testAllProjectsOpensTheWholeSheetWithTheRest() {
        openPicker()
        let all = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'All projects, '")).firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 10))
        let part = app.navigationBars["New session"].frame.minY
        XCTAssertTrue(part > app.frame.height / 4, "it opens at part of the screen")
        all.tap()
        XCTAssertTrue(all.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["New session"].frame.minY < part, "and grows to the whole of it")
    }

    func testSearchingFindsAProjectThatIsNotRecent() {
        openPicker()
        app.buttons["Search"].firstMatch.tap()
        let field = app.searchFields["Search projects"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("store")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'storefront'")).firstMatch.waitForExistence(timeout: 5))
    }

    func testScratchOpensTheWriteScreenOfASessionWithNoProject() {
        openPicker()
        let scratch = app.buttons["Scratch session, No project"]
        XCTAssertTrue(scratch.waitForExistence(timeout: 20))
        scratch.tap()
        XCTAssertTrue(app.textFields["Message"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["A new empty folder, not a project, kept for a few days."].waitForExistence(timeout: 10))
    }
}
