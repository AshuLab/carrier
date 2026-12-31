import XCTest

/// The side menu and the hosts (`docs/ios/servers.md`): how it opens and closes, what it opens, a host's page and its groups, what Edit host refuses and Network. Walked on the fixture servers
/// (`--fixture-open`). How to run it is in `ios/AGENTS.md` (UI tests).
@MainActor final class RemoteHostsTests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    private func launch(_ options: [String]) {
        app = XCUIApplication()
        app.launchArguments = ["--fixture"] + options
        app.launch()
    }

    private func element(_ text: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch }

    private func scrolled(to element: XCUIElement) -> Bool {
        for _ in 0..<5 where element.exists == false || element.isHittable == false { app.swipeUp() }
        return element.exists
    }

    private var menuButton: XCUIElement { app.buttons["Menu"].firstMatch }
    private var closeMenu: XCUIElement { app.buttons["Close the menu"].firstMatch }

    /// Drags as a finger does, in points from the left of the screen.
    private func drag(from start: CGFloat, to end: CGFloat, y: CGFloat = 0.5, slowly: Bool = true) {
        let corner = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: y))
        corner.withOffset(CGVector(dx: start, dy: 0)).press(forDuration: 0.05, thenDragTo: corner.withOffset(CGVector(dx: end, dy: 0)), withVelocity: slowly ? .slow : .fast, thenHoldForDuration: slowly ? 0.2 : 0)
    }

    private func isOpen(_ open: Bool, _ why: String) {
        XCTAssertTrue(closeMenu.waitForExistence(timeout: open ? 5 : 1) == open || (open == false && closeMenu.waitForNonExistence(timeout: 3)), why)
        Thread.sleep(forTimeInterval: 0.5)
    }

    func testTheMenuOpensWithItsButtonAndAddsAHost() {
        launch(["--fixture-tab", "sessions"])
        XCTAssertTrue(menuButton.waitForExistence(timeout: 20))
        keep("closed")
        menuButton.tap()
        isOpen(true, "the button opens it")
        XCTAssertTrue(element("Mac Studio").isHittable)
        XCTAssertTrue(element("connected").exists, "how many hosts are connected")
        keep("menu")
        app.buttons["Add Remote Host"].tap()
        XCTAssertTrue(app.buttons["Scan code"].waitForExistence(timeout: 5))
        app.buttons["Type the address instead"].tap()
        XCTAssertTrue(app.staticTexts["Type the address your host shows."].waitForExistence(timeout: 5))
        app.buttons["Back"].firstMatch.tap()
        app.buttons["Close"].firstMatch.tap()
        isOpen(true, "back on the menu")
        closeMenu.tap()
        isOpen(false, "a tap on the page closes it")
        XCTAssertTrue(menuButton.isHittable)
    }

    func testADragFromTheEdgeOpensTheMenuAndARowsSwipeStillPins() {
        launch(["--fixture-tab", "sessions"])
        XCTAssertTrue(menuButton.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1.5)
        drag(from: 4, to: 290)
        isOpen(true, "a drag from the edge")
        drag(from: 340, to: 60)
        isOpen(false, "a drag back")
        drag(from: 4, to: 70)
        isOpen(false, "a short slow one returns")
        drag(from: 4, to: 150, slowly: false)
        isOpen(true, "a quick one opens")
        drag(from: 340, to: 200, slowly: false)
        isOpen(false, "a quick one closes")
        drag(from: 90, to: 330)
        isOpen(false, "a row's swipe is the row's")
        XCTAssertTrue(app.buttons["Pin"].exists || app.buttons["Unpin"].exists || element("Pinned").exists, "the row's own action")
        app.swipeUp()
        isOpen(false, "a scroll")
    }

    func testAHostAndSettingsOpenOverTheTabAndGoBackToIt() {
        launch(["--fixture-tab", "projects"])
        XCTAssertTrue(menuButton.waitForExistence(timeout: 20))
        menuButton.tap()
        isOpen(true, "the menu")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mac Studio'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Edit host"].waitForExistence(timeout: 5))
        isOpen(false, "the menu left")
        XCTAssertFalse(menuButton.exists, "a pushed page has no menu")
        drag(from: 2, to: 320)
        XCTAssertTrue(app.staticTexts["Projects"].firstMatch.waitForExistence(timeout: 5), "its left edge goes back")
        isOpen(false, "and not to the menu")
        menuButton.tap()
        isOpen(true, "the menu again")
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Settings"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(menuButton.waitForExistence(timeout: 1))
        keep("settings")
        XCTAssertTrue(scrolled(to: element("Carrier 0")) || element("iOS").exists, "the app's version")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(menuButton.waitForExistence(timeout: 5))
    }

    func testTheMenuSaysWhatIsWrongAndALongPressRemovesAHost() {
        launch(["--fixture-tab", "servers", "--fixture-older"])
        XCTAssertTrue(closeMenu.waitForExistence(timeout: 20))
        isOpen(true, "opened by the launch argument")
        XCTAssertTrue(app.buttons["Try again"].waitForExistence(timeout: 20), "a host that does not answer")
        keep("something wrong")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'build-box'")).firstMatch.press(forDuration: 1)
        XCTAssertTrue(app.buttons["Reconnect"].waitForExistence(timeout: 5))
        keep("long press")
        app.buttons["Remove Remote Host"].firstMatch.tap()
        XCTAssertTrue(element("Remove build-box?").waitForExistence(timeout: 5))
    }

    /// What is chosen for the calls, inside Edit host, is the host's: it is there after the page closes, with nothing to save.
    func testAHostsCallsAreChosenOnItsPage() {
        launch(["--fixture-open", "calls", "--fixture-server", "Mac Studio"])
        let provider = app.buttons["Provider, Claude Work"]
        XCTAssertTrue(provider.waitForExistence(timeout: 20))
        keep("calls")
        provider.tap()
        app.buttons["Codex"].tap()
        keep("provider")
        app.navigationBars["Provider"].buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Provider, Codex"].waitForExistence(timeout: 5))
        app.buttons["Voice, Sarah"].tap()
        let voice = app.buttons["James, Deep, serious"]
        XCTAssertTrue(app.buttons["Sarah, Low, mellow"].waitForExistence(timeout: 5))
        XCTAssertTrue(scrolled(to: voice))
        voice.tap()
        XCTAssertTrue(voice.isSelected)
        app.buttons["Listen to James"].tap()
        keep("voices")
        app.navigationBars["Voice"].buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Voice, James"].waitForExistence(timeout: 5))
        app.navigationBars["Calls"].buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Calls"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Save"].isEnabled)
        app.buttons["Calls"].tap()
        XCTAssertTrue(app.buttons["Voice, James"].waitForExistence(timeout: 10))
    }

    func testAHostWithNoProjectsSaysHowToAddOne() {
        launch(["--fixture-open", "projects", "--fixture-server", "Mac Studio", "--fixture-no-projects"])
        XCTAssertTrue(app.staticTexts["No projects on this host yet"].waitForExistence(timeout: 20))
        keep("no projects")
        app.buttons["New project"].tap()
        XCTAssertTrue(app.navigationBars["New project"].waitForExistence(timeout: 5))
        launch(["--fixture-tab", "projects", "--fixture-no-projects"])
        XCTAssertTrue(app.staticTexts["No projects on this host yet"].firstMatch.waitForExistence(timeout: 20))
        keep("no projects, tab")
    }

    private func keep(_ name: String) {
        Thread.sleep(forTimeInterval: 0.6)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        (shot.name, shot.lifetime) = (name, .keepAlways)
        add(shot)
    }

    func testAHostsPageHasItsGroupsAndItsBar() {
        launch(["--fixture-open", "server", "--fixture-server", "Mac Studio"])
        XCTAssertTrue(app.buttons["Edit host"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["New session"].isEnabled)
        XCTAssertTrue(app.staticTexts["Now"].waitForExistence(timeout: 10))
        XCTAssertTrue(element("Needs you").exists, "the sessions' badge")
        XCTAssertTrue(app.staticTexts["Limits"].exists)
        XCTAssertTrue(element("Claude Work").waitForExistence(timeout: 10))
        for door in ["All sessions", "Projects", "Usage, last 7 days", "Network"] {
            XCTAssertTrue(scrolled(to: element(door)), door)
        }
        XCTAssertTrue(element("Carrier fixture").exists, "the computer and the version at the foot")
    }

    func testAHostThatDoesNotAnswerSaysWhatToCheckAndStartsNoSession() {
        launch(["--fixture-open", "server", "--fixture-server", "build-box"])
        XCTAssertTrue(app.staticTexts["Check the host"].waitForExistence(timeout: 20) || element("Check the host").exists)
        XCTAssertTrue(app.buttons["Try again"].exists)
        XCTAssertTrue(app.buttons["Open Tailscale"].exists)
        XCTAssertFalse(app.buttons["New session"].isEnabled)
    }

    func testEditHostSavesOnlyAChangeThatReadsAndAsksBeforeDroppingIt() {
        launch(["--fixture-open", "edit", "--fixture-server", "Mac Studio"])
        let save = app.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 20))
        XCTAssertFalse(save.isEnabled, "nothing changed yet")
        let address = app.textFields["Address"]
        address.tap()
        app.buttons["Clear the address"].tap()
        address.typeText("home.local")
        XCTAssertTrue(element("A plain ws address must be on Tailscale").waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled)
        app.buttons["Clear the address"].tap()
        address.typeText("100.64.0.9")
        XCTAssertTrue(save.isEnabled)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(element("Discard changes?").waitForExistence(timeout: 5))
        app.buttons["Discard"].tap()
        XCTAssertTrue(app.buttons["Edit host"].waitForExistence(timeout: 5))
    }

    func testNetworkSaysWhatThePhoneKnows() {
        launch(["--fixture-open", "network", "--fixture-server", "Mac Studio"])
        XCTAssertTrue(app.staticTexts["From this device"].waitForExistence(timeout: 20))
        for words in ["127.0.0.1", "This device", "Your device", "ms"] { XCTAssertTrue(element(words).waitForExistence(timeout: 10), words) }
    }
}
