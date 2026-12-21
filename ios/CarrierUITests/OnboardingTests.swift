import XCTest

/// The first run (`docs/ios/servers.md`): splash, welcome, connect and connected, with the states of the connect step. Walked on the fixture servers, each screen kept as a picture.
@MainActor final class OnboardingTests: XCTestCase {
    private var app = XCUIApplication()

    private func launch(_ options: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-empty", "--fixture-tailscale", "on"] + options
        app.launch()
    }

    private func attach(_ name: String) {
        // the screen comes into place first
        Thread.sleep(forTimeInterval: 1.5)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func button(_ title: String) -> XCUIElement { app.buttons[title].firstMatch }

    private func text(_ start: String) -> XCUIElement { app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }

    private func tap(_ title: String) {
        XCTAssertTrue(button(title).waitForExistence(timeout: 10), title)
        button(title).tap()
    }

    /// From the welcome to the address form, and there the fixture server `name` as if its code was scanned.
    private func enter(_ name: String) {
        tap("Get started")
        tap("Type the address instead")
        let chip = button(name)
        XCTAssertTrue(chip.waitForExistence(timeout: 10))
        for _ in 0..<4 where chip.isHittable == false { app.swipeUp() }
        chip.tap()
    }

    func testTheMainButtonIsFiftyHighAndStaysPutFromStepToStep() {
        launch()
        XCTAssertTrue(button("Get started").waitForExistence(timeout: 20))
        attach("2-welcome")
        let welcome = button("Get started").frame
        XCTAssertEqual(welcome.height, 50, accuracy: 1)
        button("Get started").tap()
        XCTAssertTrue(button("Scan code").waitForExistence(timeout: 10))
        attach("3-connect-desktop")
        XCTAssertEqual(button("Scan code").frame.midY, welcome.midY, accuracy: 1)
        XCTAssertTrue(text("Tailscale is on").exists)
        app.buttons["Terminal"].tap()
        XCTAssertTrue(text("Install Carrier").waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'carrier server --listen tailscale'")).firstMatch.exists)
        XCTAssertEqual(app.buttons.matching(identifier: "Copy").count, 3)
        attach("4-connect-terminal")
        tap("Back")
        XCTAssertTrue(button("Get started").waitForExistence(timeout: 5))
    }

    func testTailscaleOffSaysSoAndScanStillWorks() {
        continueAfterFailure = false
        app.launchArguments = ["--fixture", "--fixture-empty", "--fixture-tailscale", "off", "--fixture-scan"]
        app.launch()
        tap("Get started")
        XCTAssertTrue(button("Tailscale is off · Open it").waitForExistence(timeout: 10))
        attach("5-connect-tailscale-off")
        XCTAssertTrue(button("Scan code").isEnabled)
        button("Scan code").tap()
        XCTAssertTrue(app.staticTexts["Point at the code"].waitForExistence(timeout: 10))
        attach("6-scan")
        tap("Cancel")
        XCTAssertTrue(button("Scan code").waitForExistence(timeout: 5))
    }

    func testAScanWithNoCameraLeavesTheAddressForm() {
        launch()
        tap("Get started")
        tap("Scan code")
        XCTAssertTrue(text("This iPhone cannot scan codes here").waitForExistence(timeout: 10))
        attach("7-address")
        tap("Back")
        XCTAssertTrue(button("Scan code").waitForExistence(timeout: 5))
    }

    func testAHostThatAsksForATokenAndThenTheConnectedScreen() {
        launch()
        enter("Home server")
        XCTAssertTrue(app.staticTexts["A token is needed"].waitForExistence(timeout: 15))
        attach("8-token")
        XCTAssertFalse(button("Connect").isEnabled)
        app.secureTextFields.firstMatch.tap()
        app.typeText("wrong")
        tap("Connect")
        XCTAssertTrue(text("That token was not accepted").waitForExistence(timeout: 10))
        app.secureTextFields.firstMatch.tap()
        app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12) + "fixture-token")
        tap("Connect")
        XCTAssertTrue(app.staticTexts["You’re connected"].waitForExistence(timeout: 15))
    }

    func testNothingAnswersAndTheAddressCanBeChanged() {
        launch()
        enter("build-box")
        XCTAssertTrue(app.staticTexts["Nothing answered"].waitForExistence(timeout: 20))
        XCTAssertTrue(button("Try again").exists)
        attach("9-nothing-answered")
        tap("Change the address")
        XCTAssertTrue(app.staticTexts["Type the address your host shows."].waitForExistence(timeout: 5))
    }

    func testConnectedCountsWhatTheHostHasAndOpensTheSessions() {
        launch()
        enter("Mac Studio")
        XCTAssertTrue(app.staticTexts["You’re connected"].waitForExistence(timeout: 15))
        XCTAssertTrue(text("Needs you").waitForExistence(timeout: 10) || app.buttons.matching(NSPredicate(format: "label CONTAINS 'Needs you'")).firstMatch.exists)
        Thread.sleep(forTimeInterval: 2)
        attach("10-connected")
        tap("Open my sessions")
        XCTAssertTrue(app.staticTexts["Sessions"].waitForExistence(timeout: 10))
    }

    func testTheSplashComesBeforeTheWelcomeAndOnlyOnce() {
        launch(["--fixture-splash"])
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "1-splash"
        shot.lifetime = .keepAlways
        add(shot)
        XCTAssertTrue(button("Get started").waitForExistence(timeout: 20))
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(button("Get started").waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Carrier"].exists)
    }
}
