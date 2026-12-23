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
