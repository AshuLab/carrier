import XCTest

/// The share sheet of another app, opened from fixture mode's showcase: the fake servers answer only while the app is in front.
/// It needs a signed build (no `CODE_SIGNING_ALLOWED=NO`): the servers reach the sheet through the Keychain group both share.
@MainActor final class ShareTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testAPictureIsSentToASession() {
        let app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-share", "--fixture-open", "servers"]
        app.launch()
        let showcase = app.buttons["Showcase (fixture mode)"]
        XCTAssertTrue(app.staticTexts["Mac Studio"].firstMatch.waitForExistence(timeout: 20))
        for _ in 0..<6 where showcase.isHittable == false { app.swipeUp() }
        showcase.tap()
        app.buttons["Share a picture"].tap()

        let carrier = app.cells["Carrier"].firstMatch
        XCTAssertTrue(carrier.waitForExistence(timeout: 10), "Carrier is in the share sheet")
        carrier.tap()

        // the lock is on by default: the sheet asks for the person first, and the Simulator takes any passcode
        let passcode = XCUIApplication(bundleIdentifier: "com.apple.springboard").secureTextFields.firstMatch
        XCTAssertTrue(passcode.waitForExistence(timeout: 20), "it asks before it shows a session")
        XCTAssertFalse(app.searchFields.firstMatch.exists)
        passcode.typeText("1\n")

        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 20), "the sessions")
        keep("list")
        let send = app.buttons["Send"].firstMatch
        XCTAssertFalse(send.isEnabled, "nobody is chosen yet")
        search.tap()
        search.typeText("Release 0.36")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Release 0.36.0'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(row.isSelected)
        keep("chosen")
        send.tap()
        XCTAssertTrue(search.waitForNonExistence(timeout: 10), "it is sent and the sheet closes")
    }

    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        (shot.name, shot.lifetime) = (name, .keepAlways)
        add(shot)
    }
}
