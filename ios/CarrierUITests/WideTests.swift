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

    /// Folds the phone and opens it again. An iPad stays wide when it turns, so there it only turns: what the two layouts hand to each other is proven on a Duo.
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

    /// Fleet turns the sidebar into its list, and its epic opens beside it.
    func testFleetTurnsTheSidebarIntoItsListAndBack() throws {
        try launch()
        row("Route changes on Linux").tap()
        XCTAssertTrue(feed.waitForExistence(timeout: 10))
        showList()
        let fleet = app.buttons["Fleet"].firstMatch
        XCTAssertEqual(fleet.value as? String, "4 epics need you")
        fleet.tap()
        let asked = "Notice when the connection drops"
        XCTAssertTrue(row(asked + ",").waitForExistence(timeout: 20))
        XCTAssertFalse(row("Route changes on Linux,").exists, "the sessions made room")
        attach("16-fleet")
        row(asked + ",").tap()
        XCTAssertTrue(app.staticTexts[asked].firstMatch.waitForExistence(timeout: 10))
        attach("17-fleet-epic")
        showList()
        XCTAssertTrue(isMarked(asked + ","), "the open epic is marked")
        changeScreen {
            if XCUIDevice.shared.hinge != nil { XCTAssertFalse(app.tabBars.firstMatch.isHittable, "folded, the epic is still over the list") }
            attach("18-fleet-turned")
        }
        XCTAssertTrue(app.staticTexts[asked].firstMatch.waitForExistence(timeout: 10), "the epic stays")
        showList()
        app.buttons["Fleet"].firstMatch.tap()
        XCTAssertTrue(feed.waitForExistence(timeout: 5), "again goes back to the conversation")
        showList()
        XCTAssertTrue(isMarked("Route changes on Linux"))
    }

    /// Folded, the page beside the sidebar is over Sessions, with the side menu under its root; opened again it is beside the sidebar.
    func testAHostsPageAndSettingsStayWhenTheDuoFolds() throws {
        try launch()
        try XCTSkipIf(XCUIDevice.shared.hinge == nil, "only a Duo folds")
        app.buttons["Remote Hosts"].firstMatch.tap()
        row("Mac Studio").tap()
        XCTAssertTrue(app.buttons["Edit host"].waitForExistence(timeout: 10))
        changeScreen {
            XCTAssertTrue(app.buttons["Edit host"].waitForExistence(timeout: 5), "the host's page, folded")
            attach("15-folded-host")
        }
        XCTAssertTrue(app.buttons["Edit host"].waitForExistence(timeout: 5), "and opened again")
        showList()
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Settings"].firstMatch.waitForExistence(timeout: 5))
        XCUIDevice.shared.hinge?.angle = 0
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertTrue(app.staticTexts["Settings"].firstMatch.waitForExistence(timeout: 5), "Settings, folded")
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Menu"].waitForExistence(timeout: 5), "going back is Sessions, with its menu")
        app.buttons["Menu"].tap()
        XCTAssertTrue(app.buttons["Close the menu"].waitForExistence(timeout: 5))
        attach("16-folded-menu")
        XCUIDevice.shared.hinge?.angle = .pi
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertFalse(app.buttons["Close the menu"].exists, "no side menu beside the sidebar")
        showList()
        XCTAssertTrue(app.buttons["Remote Hosts"].firstMatch.exists)
    }

    func testAnEpicOpenedFromAHostsPageStaysWhenTheDuoOpens() throws {
        try launch()
        try XCTSkipIf(XCUIDevice.shared.hinge == nil, "only a Duo folds")
        XCUIDevice.shared.hinge?.angle = 0
        XCTAssertTrue(app.buttons["Menu"].waitForExistence(timeout: 10))
        app.buttons["Menu"].tap()
        row("Work Mac").tap()
        let fleet = row("Fleet, ")
        XCTAssertTrue(app.buttons["Edit host"].waitForExistence(timeout: 10))
        // on the Duo's outer screen the row is under the fold, where the list has not made it yet
        for _ in 0..<4 where fleet.exists == false || fleet.isHittable == false { app.swipeUp() }
        fleet.tap()
        row("Export reports to CSV").tap()
        XCTAssertTrue(app.buttons["On GitHub"].waitForExistence(timeout: 10))
        XCUIDevice.shared.hinge?.angle = .pi
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertTrue(app.buttons["On GitHub"].waitForExistence(timeout: 5), "the epic, and not the host's page")
        XCTAssertFalse(app.buttons["Edit host"].exists)
    }

    func testWhatAPageWasOverComesBackAfterTheDuoFolds() throws {
        try launch()
        try XCTSkipIf(XCUIDevice.shared.hinge == nil, "only a Duo folds")
        row("Run the integration tests").tap()
        XCTAssertTrue(title("Run the integration tests").waitForExistence(timeout: 10))
        showList()
        app.buttons["Remote Hosts"].firstMatch.tap()
        row("Mac Studio").tap()
        XCTAssertTrue(app.buttons["Edit host"].waitForExistence(timeout: 10))
        XCUIDevice.shared.hinge?.angle = 0
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(title("Run the integration tests").waitForExistence(timeout: 5), "the chat it was over")
        attach("19-folded-chat")
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Menu"].waitForExistence(timeout: 5), "and then the list")
        XCUIDevice.shared.hinge?.angle = .pi
        Thread.sleep(forTimeInterval: 1.5)
        showList()
        app.buttons["Settings"].firstMatch.tap()
        row("Appearance").tap()
        XCTAssertTrue(app.navigationBars["Appearance"].waitForExistence(timeout: 5))
        XCUIDevice.shared.hinge?.angle = 0
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(row("Appearance").waitForExistence(timeout: 5), "Settings, from one of its pages")
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Menu"].waitForExistence(timeout: 5))
        XCUIDevice.shared.hinge?.angle = .pi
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

    private func openLong() {
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5), "the search is in the sidebar")
        search.tap()
        search.typeText("Long conversation")
        attach("10-search")
        row("Long conversation").tap()
        XCTAssertTrue(title("Long conversation").waitForExistence(timeout: 10))
    }

    /// Scrolls up to a message that says its turn, so it can be found again.
    private func readUp() throws -> XCUIElement {
        let turns = feed.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '(turn '"))
        var read: XCUIElement?
        for _ in 0..<8 where read == nil {
            feed.swipeDown()
            read = turns.allElementsBoundByIndex.first { $0.frame.minY > 130 && $0.frame.minY < 420 }
        }
        Thread.sleep(forTimeInterval: 1)
        return try XCTUnwrap(read, "a message with its turn is on screen")
    }

    func testAnotherPageGivesTheConversationBackAsItWas() throws {
        try launch()
        openLong()
        let message = try readUp()
        let label = message.label
        let top = message.frame.minY
        for stay in [0.5, 4] {
            showList()
            app.buttons["Settings"].firstMatch.tap()
            XCTAssertTrue(app.staticTexts["Settings"].firstMatch.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: stay)
            showList()
            app.buttons["Settings"].firstMatch.tap()
            XCTAssertTrue(feed.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1.5)
            let same = feed.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
            XCTAssertTrue(same.exists, "the message being read, after \(stay) s")
            if same.exists { XCTAssertEqual(same.frame.minY, top, accuracy: 60) }
        }
        attach("14-back")
    }

    func testAChatSaysThatOthersWaitWhileTheListIsOutOfSight() throws {
        try launch()
        row("Memory benchmark").tap()
        XCTAssertTrue(title("Memory benchmark").waitForExistence(timeout: 20))
        if app.buttons["Projects"].firstMatch.waitForExistence(timeout: 2) {
            app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'sidebar'")).firstMatch.tap()
        }
        let waiting = app.buttons.matching(NSPredicate(format: "label ENDSWITH 'need you'")).firstMatch
        XCTAssertTrue(waiting.waitForExistence(timeout: 5))
        attach("15-waiting")
        waiting.tap()
        XCTAssertTrue(app.buttons["Projects"].firstMatch.waitForExistence(timeout: 5), "the list is back")
    }

    func testADraftDiscardedWhileItIsOpenDoesNotComeBack() throws {
        try launch()
        newSession(in: "api-core")
        box.tap()
        box.typeText("never mind this")
        showList()
        app.buttons["Settings"].firstMatch.tap()
        showList()
        let draft = app.buttons.matching(NSPredicate(format: "label CONTAINS 'never mind this'")).firstMatch
        XCTAssertTrue(draft.waitForExistence(timeout: 8))
        app.buttons["Settings"].firstMatch.tap()
        showList()
        attach("16-draft-open")
        XCTAssertTrue(draft.isSelected, "the open draft is marked")
        draft.press(forDuration: 1.2)
        app.buttons["Delete draft"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["No session open"].waitForExistence(timeout: 5) || covers)
        app.buttons["Projects"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 3)
        showList()
        XCTAssertFalse(draft.exists, "leaving it saved nothing")
        attach("17-discarded")
    }

    func testTheConversationItsWordsAndItsPlaceStayWhenTheScreenChanges() throws {
        try launch()
        openLong()
        box.tap()
        box.typeText("half written")
        let message = try readUp()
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
        if same.exists { XCTAssertEqual(same.frame.minY, top, accuracy: 60) }
        showList()
        XCTAssertTrue(isMarked("Long conversation"), "still marked")
    }

    func testAPhoneOnItsSideKeepsItsTabs() throws {
        try XCTSkipIf(isWide)
        app.launchArguments = ["--fixture"]
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        try XCTSkipIf(app.frame.width < 930, "needs the width of a Pro Max")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'sidebar'")).firstMatch.exists)
        app.buttons["Menu"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Close the menu"].waitForExistence(timeout: 5))
        row("build-box").swipeUp()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(app.buttons["Settings"].firstMatch.isHittable, "Settings is after the hosts")
        XCTAssertLessThanOrEqual(app.buttons["Add Remote Host"].firstMatch.frame.maxY, app.buttons["Settings"].firstMatch.frame.minY, "and over none of them")
        attach("17-menu-on-its-side")
    }
}
