import XCTest

/// The Settings tab: the Mac's pages the phone draws, what only the Mac has left out, and a search that opens the row it found. How to run it
/// is in `ios/AGENTS.md` (UI tests).
@MainActor final class SettingsTests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-tab", "settings"]
        app.launch()
    }

    private func element(_ text: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch }

    private func scrolled(to element: XCUIElement) -> Bool {
        for _ in 0..<6 where element.exists == false || element.isHittable == false { app.swipeUp() }
        return element.exists
    }

    private func open(_ page: String) {
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", page)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), page)
        row.tap()
        XCTAssertTrue(app.navigationBars[page].waitForExistence(timeout: 5), page)
    }

    private func back() { app.navigationBars.buttons.element(boundBy: 0).tap() }

    func testEveryPageHasItsGroupsAndNothingTheMacAloneHas() {
        open("Appearance")
        XCTAssertTrue(element("Color scheme").waitForExistence(timeout: 5))
        XCTAssertFalse(element("Text size, ").exists)
        for row in ["Accent color", "Interface icons", "Icon weight", "Font", "Line height", "Line numbers"] {
            XCTAssertTrue(scrolled(to: element(row)), row)
        }
        back()
        open("Chat")
        for row in ["Line spacing", "Message spacing", "Show reasoning", "While the agent works"] { XCTAssertTrue(scrolled(to: element(row)), row) }
        XCTAssertFalse(element("Check spelling").exists)
        XCTAssertFalse(element("Context and limits").exists)
        back()
        open("Sessions list")
        for row in ["Project icon", "Branch", "Pull request", "Lines changed", "Providers", "Age"] { XCTAssertTrue(scrolled(to: app.switches[row].firstMatch), row) }
        back()
        open("General")
        for row in ["Time format", "12 or 24 hours", "Ask before deleting a session"] { XCTAssertTrue(element(row).waitForExistence(timeout: 5), row) }
        back()
        open("About")
        XCTAssertTrue(element("Release notes").waitForExistence(timeout: 5))
    }

    func testResetAsksFirst() {
        open("Chat")
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "to defaults")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Reset"].waitForExistence(timeout: 5))
    }

    func testASearchOpensTheRowItFound() {
        XCTAssertTrue(element("Appearance").waitForExistence(timeout: 20))
        app.buttons["Search"].firstMatch.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("line numbers")
        let found = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Line numbers")).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 5))
        found.tap()
        let row = element("In code blocks and command output")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.isHittable, "the row is brought into view")
    }
}
