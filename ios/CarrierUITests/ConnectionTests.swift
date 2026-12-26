import XCTest

/// How a server that does not answer or needs the person is told (`docs/ios/servers.md`): one capsule a screen, its sheet, and what is off meanwhile. Walked on the fixture servers.
@MainActor final class ConnectionTests: XCTestCase {
    private var app = XCUIApplication()

    private func launch(_ options: [String]) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--fixture"] + options
        app.launch()
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func button(_ start: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }

    func testSeveralProblemsAreOneCapsuleWhoseSheetListsThemAndLeadsToTheToken() {
        launch(["--fixture-tab", "sessions"])
        let capsule = button("2 hosts need attention")
        XCTAssertTrue(capsule.waitForExistence(timeout: 30))
        capsule.tap()
        let token = button("Home server")
        XCTAssertTrue(token.waitForExistence(timeout: 5))
        attach("sheet-list")
        token.tap()
        XCTAssertTrue(app.secureTextFields.firstMatch.waitForExistence(timeout: 5), "the token field of that server")
        attach("sheet-token")
    }

    func testASwipeOnAServerThatDoesNotAnswerSaysSoInAToastAndOpensNoAlert() {
        launch(["--fixture-tab", "sessions", "--fixture-all-down"])
        let capsule = button("Offline")
        XCTAssertTrue(capsule.waitForExistence(timeout: 60))
        button("Memory benchmark").swipeRight()
        if button("Unpin").exists { button("Unpin").tap() }
        XCTAssertTrue(app.staticTexts["Offline. Try again when the host answers."].waitForExistence(timeout: 3))
        attach("toast")
        XCTAssertFalse(app.alerts.firstMatch.exists)
        capsule.tap()
        XCTAssertTrue(button("Try again").waitForExistence(timeout: 5))
        attach("sheet-all-down")
    }

    func testAChatThatWasReadIsReadAgainFromTheCacheWhileItsServerIsDown() {
        let cache = "/tmp/carrier-uitest-cache-\(UUID().uuidString)"
        addTeardownBlock { @MainActor [app] in
            // the app goes on writing the folder while it runs
            app.terminate()
            try? FileManager.default.removeItem(atPath: cache)
        }
        app.launchEnvironment = ["CARRIER_SESSION_CACHE": cache]
        app.launchArguments = ["--fixture", "--fixture-session", "Run the integration tests", "--fixture-host-down"]
        continueAfterFailure = false
        app.launch()
        XCTAssertTrue(button("Yes").waitForExistence(timeout: 30))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(button("3 hosts need attention").waitForExistence(timeout: 60), "Mac Studio is down too, with the one that never answers and the one that wants a token")
        button("Run the integration tests").tap()
        XCTAssertTrue(app.buttons["Copy message"].firstMatch.waitForExistence(timeout: 10), "what was read is still there")
        XCTAssertTrue(button("Offline").waitForExistence(timeout: 60))
        XCTAssertFalse(app.staticTexts["Not on this device yet"].exists)
        attach("chat-offline-cached")
    }

    func testAnApprovalCannotBeAnsweredWhileItsServerDoesNotAnswer() {
        launch(["--fixture-session", "Run the integration tests", "--fixture-host-down"])
        let capsule = button("Offline")
        XCTAssertTrue(capsule.waitForExistence(timeout: 60))
        let allow = button("Yes")
        XCTAssertTrue(allow.waitForExistence(timeout: 5))
        XCTAssertFalse(allow.isEnabled)
        XCTAssertTrue(app.buttons["Minimize"].isEnabled, "the card still gets out of the way of the chat")
        attach("chat-offline-approval")
        capsule.tap()
        XCTAssertTrue(app.staticTexts["Can't reach Mac Studio"].waitForExistence(timeout: 5))
        attach("sheet-one-host")
    }
}
