import XCTest

/// The Remote Hosts tab (`docs/ios/servers.md`, Remote Hosts): the list with the ones that need something on top, a host's page and its groups, what Edit host refuses and Network. Walked on the fixture servers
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

    /// The round button never becomes the selected tab, so what it opens is on screen at once: the onboarding's connect step, which closes back to the list.
    func testTheRoundButtonOpensTheConnectStepAndClosingItReturnsToTheList() {
        launch(["--fixture-tab", "servers"])
        let add = app.buttons["Add Remote Host"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 20))
        add.tap()
        XCTAssertTrue(app.buttons["Scan code"].waitForExistence(timeout: 5))
        app.buttons["Type the address instead"].tap()
        XCTAssertTrue(app.staticTexts["Type the address your host shows."].waitForExistence(timeout: 5))
        app.buttons["Back"].firstMatch.tap()
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Remote Hosts"].waitForExistence(timeout: 5))
    }

    func testTheListPutsWhatNeedsAttentionFirst() {
        launch(["--fixture-tab", "servers"])
        XCTAssertTrue(app.staticTexts["Remote Hosts"].waitForExistence(timeout: 20), "the title")
        let attention = element("Needs attention"), connected = element("Connected, 2")
        XCTAssertTrue(attention.waitForExistence(timeout: 20))
        XCTAssertTrue(connected.waitForExistence(timeout: 20))
        XCTAssertLessThan(attention.frame.minY, connected.frame.minY)
        XCTAssertLessThan(element("build-box").frame.minY, element("Mac Studio").frame.minY)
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
