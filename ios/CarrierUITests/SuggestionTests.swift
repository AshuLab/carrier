import XCTest

@MainActor final class SuggestionTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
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

    func testAPickedMentionGoesWithTheMessage() {
        let app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-session", "Release 0.36.0"]
        app.launch()
        let box = app.textFields["Message"]
        XCTAssertTrue(box.waitForExistence(timeout: 20))
        box.tap()
        box.typeText("ask @")
        app.buttons["Sessions"].tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Prepare the release notes'")).firstMatch.tap()
        app.buttons["Send"].tap()
        let reply = app.descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS 'Named in the message: @Prepare the release notes'")).firstMatch
        XCTAssertTrue(reply.waitForExistence(timeout: 15), "the host got the mention")
    }

    func testTheBoxStaysAboveTheKeyboardInLandscapeAndWithLargeText() {
        let session = ["--fixture-session", "Release 0.36.0"], new = ["--fixture-new", "carrier"]
        let normal = "UICTContentSizeCategoryL", large = "UICTContentSizeCategoryAccessibilityXL"
        for (orientation, size, screen) in [(UIDeviceOrientation.landscapeLeft, normal, session), (.landscapeLeft, normal, new), (.portrait, large, session), (.landscapeLeft, large, session)] {
            XCUIDevice.shared.orientation = .portrait
            let app = XCUIApplication()
            app.launchArguments = ["--fixture", "-UIPreferredContentSizeCategoryName", size] + screen
            app.launch()
            let box = app.textFields["Message"]
            XCTAssertTrue(box.waitForExistence(timeout: 20))
            XCUIDevice.shared.orientation = orientation
            box.tap()
            box.typeText("/")
            sleep(2)
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = "\(orientation.rawValue)-\(size)-\(screen[0])"
            shot.lifetime = .keepAlways
            add(shot)
            let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'ship'")).firstMatch
            let place = "\(orientation.rawValue) \(size) \(screen[0])"
            let short = orientation.isLandscape && (size == large || app.windows.firstMatch.frame.height < 390)
            XCTAssertEqual(row.exists && row.isHittable, short == false, "a row, \(place)")
            XCTAssertTrue(app.buttons["Send"].isHittable, "Send, \(place)")
            XCTAssertLessThanOrEqual(box.frame.maxY, app.keyboards.firstMatch.frame.minY, "the box, \(place)")
            app.terminate()
        }
    }
}
