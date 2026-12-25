import XCTest

/// The wide screens (iPad, an open iPhone Duo): the sessions stay at the left and the rest opens beside them. Run it on an iPad and on an iPhone Duo; on another iPhone it skips itself.
@MainActor final class WideTests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        let hinge = XCUIDevice.shared.hinge
        try XCTSkipIf(hinge == nil && UIDevice.current.userInterfaceIdiom != .pad, "needs a wide screen")
        if let hinge {
            hinge.angle = .pi
            // the other screen takes over a moment after the hinge
            try await Task.sleep(for: .seconds(2))
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        try await Task.sleep(for: .seconds(1))
    }

    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
        XCUIDevice.shared.hinge?.angle = 0
    }

    private func launch() {
        app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-many", "12"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        showList()
    }

    private var feed: XCUIElement { app.descendants(matching: .any)["feed"].firstMatch }

    /// `XCUIDevice.orientation` does not turn an open iPhone Duo (Xcode 27.3), so there the tests run upright, where the sidebar comes over the conversation and leaves when something is chosen.
    private var covers: Bool { app.frame.width < 750 }

    private func showList() {
        guard app.buttons["Projects"].firstMatch.waitForExistence(timeout: 4) == false else { return }
        let toggle = app.buttons["ToggleSidebar"].firstMatch.exists ? app.buttons["ToggleSidebar"].firstMatch : app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'sidebar'")).firstMatch
        toggle.tap()
        XCTAssertTrue(app.buttons["Projects"].firstMatch.waitForExistence(timeout: 5), "the sidebar is there")
    }

    private func attach(_ name: String) {
        Thread.sleep(forTimeInterval: 1.2)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func row(_ title: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch }

    func testASessionOpensBesideTheList() {
        launch()
        attach("1-empty")
        row("Route changes on Linux").tap()
        XCTAssertTrue(feed.waitForExistence(timeout: 10))
        attach("2-chat")
        if covers { showList(); attach("2b-chat-list") }
        XCTAssertTrue(row("Memory benchmark").isHittable, "the list is still there")
        row("Memory benchmark").tap()
        attach("3-other-chat")
    }

    func testTheFootOpensItsPlacesAndGoesBackToTheConversation() {
        launch()
        row("Route changes on Linux").tap()
        XCTAssertTrue(feed.waitForExistence(timeout: 10))
        for (name, shot) in [("Projects", "4-projects"), ("Remote Hosts", "5-hosts"), ("Settings", "6-settings")] {
            showList()
            app.buttons[name].firstMatch.tap()
            XCTAssertTrue(app.staticTexts[name].firstMatch.waitForExistence(timeout: 5))
            attach(shot)
        }
        showList()
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(feed.waitForExistence(timeout: 5), "a second tap goes back to the conversation")
    }

    func testTheConversationStaysWhenTheScreenChanges() {
        launch()
        row("Route changes on Linux").tap()
        XCTAssertTrue(feed.waitForExistence(timeout: 10))
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(feed.waitForExistence(timeout: 5))
        attach("7-portrait")
        guard let hinge = XCUIDevice.shared.hinge else { return }
        hinge.angle = 0
        XCTAssertTrue(feed.waitForExistence(timeout: 5), "folded, the same conversation")
        attach("8-folded")
        hinge.angle = .pi
        XCTAssertTrue(feed.waitForExistence(timeout: 5), "and open again")
    }

}
