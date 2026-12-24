import XCTest

/// `/` and `@` typed in the message box, on the fixture servers: the list opens over the box and a tap writes the name.
@MainActor final class SuggestionTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testANewSessionTakesACommandToo() {
        let app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-new", "carrier"]
        app.launch()
        let box = app.textFields["Message"]
        XCTAssertTrue(box.waitForExistence(timeout: 20))
        box.tap()
        box.typeText("/sh")
        let command = app.buttons.matching(NSPredicate(format: "label CONTAINS 'ship'")).firstMatch
        XCTAssertTrue(command.waitForExistence(timeout: 5))
        command.tap()
        XCTAssertEqual(box.value as? String, "/solve:ship ")
    }

    func testTypingASymbolOpensTheListAndATapWritesTheName() {
        let app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-session", "Release 0.36.0"]
        app.launch()
        let box = app.textFields["Message"]
        XCTAssertTrue(box.waitForExistence(timeout: 20))
        box.tap()

        box.typeText("/comp")
        let command = app.buttons.matching(NSPredicate(format: "label CONTAINS 'compact'")).firstMatch
        XCTAssertTrue(command.waitForExistence(timeout: 5), "/ lists the commands")
        command.tap()
        XCTAssertEqual(box.value as? String, "/compact ")

        box.typeText("ask @")
        XCTAssertTrue(app.buttons["Agents"].waitForExistence(timeout: 5), "@ lists agents and sessions")
        app.buttons["Sessions"].tap()
        let session = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Prepare the release notes'")).firstMatch
        XCTAssertTrue(session.waitForExistence(timeout: 5))
        session.tap()
        XCTAssertEqual(box.value as? String, "/compact ask @Prepare the release notes ")
    }
}
