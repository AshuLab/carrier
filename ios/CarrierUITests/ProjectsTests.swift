import XCTest

/// The taps of the Projects tab (`docs/ios/servers.md`, Projects): one group for each server, a tap on a project opens its page with the New session button at the top right, and the way back. Walked on the fixture servers
/// (`--fixture-tab projects`). How to run it is in `ios/AGENTS.md` (UI tests).
@MainActor final class ProjectsTests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    private func launch(_ options: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-tab", "projects"] + options
        app.launch()
    }

    private func row(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ",")).firstMatch }

    func testTheListHasAGroupForEachServerAndATapOpensTheProjectPageAndBackReturns() {
        launch()
        XCTAssertTrue(app.staticTexts["Mac Studio"].waitForExistence(timeout: 20), "the first server's group")
        XCTAssertTrue(app.staticTexts["Work Mac"].exists, "the second server's group")
        XCTAssertTrue(app.staticTexts["Projects"].exists, "the title")
        let carrier = row("carrier")
        XCTAssertTrue(carrier.waitForExistence(timeout: 10))
        carrier.tap()
        // the page: the button at the top right, the header and its groups, and no tab bar over it
        let newSession = app.buttons["New session"]
        XCTAssertTrue(newSession.waitForExistence(timeout: 10), "New session at the top of the page")
        XCTAssertTrue(app.staticTexts["Sessions of this project"].exists)
        XCTAssertTrue(app.staticTexts["Offer this project"].exists)
        XCTAssertTrue(newSession.frame.maxY < app.frame.height / 4, "it is in the top bar")
        XCTAssertFalse(app.navigationBars.staticTexts["carrier"].exists, "the header says the name")
        app.swipeUp()
        XCTAssertTrue(app.navigationBars.staticTexts["carrier"].waitForExistence(timeout: 5), "scrolled, the bar says it")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Mac Studio"].waitForExistence(timeout: 5), "back on the list")
    }

    func testNewSessionOpensTheEmptyChatOfTheProjectWithThePickerSkippedAndBackReturnsToThePage() {
        launch(["--fixture-project-page", "carrier"])
        let newSession = app.buttons["New session"]
        XCTAssertTrue(newSession.waitForExistence(timeout: 20))
        newSession.tap()
        XCTAssertTrue(app.staticTexts["What shall we do in carrier?"].waitForExistence(timeout: 20), "the empty chat, not the picker")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Sessions of this project"].waitForExistence(timeout: 10), "back on the project's page")
    }

    func testTheSessionsRowOpensTheListOfTheProjectsSessionsByState() {
        launch(["--fixture-project-page", "carrier"])
        let sessions = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Sessions of this project")).firstMatch
        XCTAssertTrue(sessions.waitForExistence(timeout: 10))
        sessions.tap()
        XCTAssertTrue(app.staticTexts["Needs you"].waitForExistence(timeout: 10), "the project's sessions, by state")
    }

    func testTheFilterKeepsTheProjectsWithoutSessionsAndSaysSo() {
        launch()
        XCTAssertTrue(row("carrier").waitForExistence(timeout: 20))
        app.buttons["Filter"].tap()
        app.buttons["Without sessions"].tap()
        XCTAssertTrue(app.staticTexts["Without sessions"].waitForExistence(timeout: 5), "the line under the title says what the filter keeps")
        XCTAssertFalse(row("carrier").exists)
    }

    func testASearchThatFindsNoProjectSaysSoWithWhatWasTyped() {
        launch()
        XCTAssertTrue(row("carrier").waitForExistence(timeout: 20))
        app.buttons["Search"].firstMatch.tap()
        let field = app.searchFields["Search projects"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("zzqx")
        XCTAssertTrue(app.staticTexts["No results"].waitForExistence(timeout: 5), "the empty state's title")
        XCTAssertTrue(app.staticTexts["Nothing matches “zzqx”"].exists, "and the line with what was typed")
        XCTAssertFalse(row("carrier").exists)
    }
}
