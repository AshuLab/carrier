import XCTest

/// The wide screens (iPad, an open iPhone Duo): the sessions stay at the left and the rest opens beside them, and nothing is lost as the screen changes.
/// Run it on an iPad and on an iPhone Duo; on another iPhone only `testAPhoneOnItsSideKeepsItsTabs` runs (it is for a large one: a Pro Max).
@MainActor final class WideTests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        let hinge = XCUIDevice.shared.hinge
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

    private var isWide: Bool { XCUIDevice.shared.hinge != nil || UIDevice.current.userInterfaceIdiom == .pad }

    private func launch() throws {
        try XCTSkipUnless(isWide, "needs a wide screen")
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

    private func title(_ name: String) -> XCUIElement { app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch }

    private var box: XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Message' AND (elementType == %d OR elementType == %d)", XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue)).firstMatch }

    /// Whether the session's row carries the mark of the open one. The conversation's title is a button that starts with the same words, and is never marked.
    private func isMarked(_ title: String) -> Bool {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND selected == true", title)).firstMatch.waitForExistence(timeout: 3)
    }

    /// Folds the phone and opens it again. An iPad stays wide when it turns, so there it only turns.
    private func changeScreen(_ between: () -> Void = {}) {
        if let hinge = XCUIDevice.shared.hinge {
            hinge.angle = 0
            Thread.sleep(forTimeInterval: 1.5)
            between()
            hinge.angle = .pi
        } else {
            XCUIDevice.shared.orientation = .portrait
            Thread.sleep(forTimeInterval: 1.5)
            between()
            XCUIDevice.shared.orientation = .landscapeLeft
        }
        Thread.sleep(forTimeInterval: 1.5)
    }

    private func newSession(in project: String) {
        showList()
        app.buttons.matching(identifier: "New session").allElementsBoundByIndex.first { $0.isHittable }?.tap()
        let found = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", project))
        XCTAssertTrue(app.staticTexts["New session"].firstMatch.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.5)
        found.allElementsBoundByIndex.last { $0.isHittable }?.tap()
        Thread.sleep(forTimeInterval: 1.5)
    }

    func testASessionOpensBesideTheListAndIsMarked() throws {
        try launch()
        attach("1-empty")
        row("Route changes on Linux").tap()
        XCTAssertTrue(title("Route changes on Linux").waitForExistence(timeout: 10))
        attach("2-chat")
        showList()
        XCTAssertTrue(isMarked("Route changes on Linux"), "the open one is marked")
        attach("2b-chat-list")
        row("Memory benchmark").tap()
        XCTAssertTrue(title("Memory benchmark").waitForExistence(timeout: 10), "the other session takes its place")
        showList()
        XCTAssertTrue(isMarked("Memory benchmark"))
        XCTAssertFalse(isMarked("Route changes on Linux"))
    }

    func testTheFootOpensItsPlacesAndGoesBackToTheConversation() throws {
        try launch()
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

    func testTheRoundButtonAddsAHostWithTheHostsOpen() throws {
        try launch()
        app.buttons["Remote Hosts"].firstMatch.tap()
        showList()
        XCTAssertTrue(app.buttons["Add Remote Host"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Add Remote Host"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Connect your host"].firstMatch.waitForExistence(timeout: 5))
    }

    func testANewSessionOverAnotherUnsentOneIsItsOwn() throws {
        try launch()
        newSession(in: "api-core")
        box.tap()
        box.typeText("words for api")
        attach("9-new")
        if app.keyboards.firstMatch.exists { app.swipeDown(velocity: .fast) }
        newSession(in: "docs")
        XCTAssertTrue(app.staticTexts["docs"].firstMatch.waitForExistence(timeout: 5), "the project just chosen")
        XCTAssertFalse((box.value as? String ?? "").contains("words for api"), "and not the other one's words")
        attach("9b-new-over-new")
    }

    func testAProjectsPageStaysWhenTheScreenChanges() throws {
        try launch()
        app.buttons["Projects"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Projects"].firstMatch.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'api-core'")).allElementsBoundByIndex.last { $0.isHittable }?.tap()
        XCTAssertTrue(app.staticTexts["Folder"].firstMatch.waitForExistence(timeout: 5))
        changeScreen { XCTAssertTrue(app.staticTexts["Folder"].firstMatch.waitForExistence(timeout: 5), "the page, and not a spinner") }
        XCTAssertTrue(app.staticTexts["Folder"].firstMatch.waitForExistence(timeout: 5))
    }

    func testTheConversationItsWordsAndItsPlaceStayWhenTheScreenChanges() throws {
        try launch()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5), "the search is in the sidebar")
        search.tap()
        search.typeText("Long conversation")
        attach("10-search")
        row("Long conversation").tap()
        XCTAssertTrue(title("Long conversation").waitForExistence(timeout: 10))
        box.tap()
        box.typeText("half written")
        // a message that says its turn, so it can be found again
        let turns = feed.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '(turn '"))
        var read: XCUIElement?
        for _ in 0..<8 where read == nil {
            feed.swipeDown()
            read = turns.allElementsBoundByIndex.first { $0.frame.minY > 130 && $0.frame.minY < 420 }
        }
        let message = try XCTUnwrap(read, "a message with its turn is on screen")
        let label = message.label
        let top = message.frame.minY
        let same = feed.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
        let end = app.buttons["Go to the latest message"].firstMatch
        XCTAssertTrue(end.exists)
        attach("11-before")
        for _ in 0..<3 {
            changeScreen {
                attach("12-changed")
                XCTAssertTrue(title("Long conversation").exists)
                XCTAssertTrue((box.value as? String ?? "").contains("half written"), "what was typed")
                XCTAssertTrue(end.exists, "still reading above the end")
            }
        }
        attach("13-after")
        XCTAssertTrue((box.value as? String ?? "").contains("half written"))
        XCTAssertTrue(same.exists, "the message being read: \(label)")
        if same.exists { XCTAssertEqual(same.frame.minY, top, accuracy: 120) }
        showList()
        XCTAssertTrue(isMarked("Long conversation"), "still marked")
    }

    func testAPhoneOnItsSideKeepsItsTabs() throws {
        try XCTSkipIf(isWide)
        app.launchArguments = ["--fixture"]
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'sidebar'")).firstMatch.exists)
    }
}
