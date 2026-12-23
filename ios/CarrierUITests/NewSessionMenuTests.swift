import XCTest

/// A new session on the phone (`docs/ios/new-session.md`): the round button's sheet with one list of projects, the server selector and the `+`, and the empty chat that a pick leaves the person on, which sending turns into the session's chat.
/// Walked on the fixture servers (`--fixture --fixture-tab <tab>`, sessions unless a test says another). How to run it is in `ios/AGENTS.md` (UI tests).
@MainActor final class NewSessionMenuTests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    private func launch(tab: String = "sessions", _ options: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-tab", tab] + options
        app.launch()
    }

    private func openPicker() {
        let button = app.buttons["New session"]
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        button.tap()
        XCTAssertTrue(app.navigationBars["New session"].waitForExistence(timeout: 10), "the picker's sheet")
    }

    private func project(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ",")).firstMatch }

    /// The title of an empty chat, which is a button that asks where again.
    private var chatTitle: XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "New session,")).firstMatch }
    private var box: XCUIElement { app.textViews["Message"].exists ? app.textViews["Message"] : app.textFields["Message"] }

    private func pick(_ name: String) {
        XCTAssertTrue(project(name).waitForExistence(timeout: 20))
        project(name).tap()
        XCTAssertTrue(app.staticTexts["What shall we do in \(name)?"].waitForExistence(timeout: 15), "the empty chat")
        XCTAssertFalse(app.navigationBars.buttons["Close"].exists, "the sheet left")
    }

    private func write(_ words: String) {
        XCTAssertTrue(app.textViews["Message"].waitForExistence(timeout: 5) || app.textFields["Message"].exists)
        box.tap()
        box.typeText(words)
    }

    func testTheSheetHasOneListAndTheTabStays() {
        launch()
        openPicker()
        XCTAssertTrue(project("carrier").waitForExistence(timeout: 20))
        XCTAssertFalse(app.staticTexts["Recent"].exists, "one list, no groups")
        XCTAssertTrue(app.buttons["More ways to start"].exists, "the + beside the search")
        XCTAssertTrue(app.navigationBars["New session"].frame.minY > app.frame.height / 4, "it opens at part of the screen")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.staticTexts["Sessions"].waitForExistence(timeout: 5), "the round button is never the selected tab")
    }

    func testTheServerSelectorNarrowsTheList() {
        launch()
        openPicker()
        XCTAssertTrue(project("carrier").waitForExistence(timeout: 20))
        app.navigationBars["New session"].buttons["Host"].tap()
        app.buttons["Work Mac"].firstMatch.tap()
        XCTAssertTrue(project("carrier").waitForNonExistence(timeout: 5), "another server's project is gone")
        XCTAssertTrue(project("docs").exists)
    }

    func testSearchingFindsAProjectAndGrowsTheSheet() {
        launch()
        openPicker()
        let part = app.navigationBars["New session"].frame.minY
        app.searchFields["Search projects"].tap()
        app.searchFields["Search projects"].typeText("store")
        XCTAssertTrue(project("storefront").waitForExistence(timeout: 5))
        XCTAssertTrue(project("carrier").waitForNonExistence(timeout: 5))
        // while the search has the keyboard the sheet has no bar; the row found is where the top of the whole sheet is
        XCTAssertTrue(project("storefront").frame.minY < part, "the sheet grew to the whole screen")
    }

    func testPlusOpensTheEmptyChatOfASessionWithNoProject() {
        launch()
        openPicker()
        let more = app.buttons["More ways to start"]
        XCTAssertTrue(more.waitForExistence(timeout: 20))
        more.tap()
        let scratch = app.buttons["Scratch session, No project"]
        XCTAssertTrue(scratch.waitForExistence(timeout: 5))
        scratch.tap()
        XCTAssertTrue(app.staticTexts["A new empty folder, not a project, kept for a few days."].waitForExistence(timeout: 15))
        XCTAssertTrue(chatTitle.label.contains("Scratch"))
    }

    func testSendingTurnsTheEmptyChatIntoTheSessionAndTheBoxStaysWhereItIs() {
        launch()
        openPicker()
        pick("carrier")
        XCTAssertTrue(chatTitle.label.contains("carrier"), "the title says where: \(chatTitle.label)")
        write("Fix the rounding")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        let send = app.buttons["Send"]
        let before = send.frame
        send.tap()
        XCTAssertTrue(app.navigationBars.buttons["More"].waitForExistence(timeout: 15), "the session's …")
        XCTAssertTrue(app.staticTexts["What shall we do in carrier?"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Fix the rounding"].firstMatch.exists, "the message is in the conversation")
        XCTAssertTrue(app.keyboards.firstMatch.exists, "the keyboard stayed")
        let stop = app.buttons["Stop"]
        let after = stop.exists ? stop.frame : send.frame
        XCTAssertEqual(after.minY, before.minY, accuracy: 1, "the box did not move")
    }

    func testTheTitleAsksWhereAgainAndKeepsWhatWasWritten() {
        launch()
        openPicker()
        pick("carrier")
        write("Keep these words")
        chatTitle.tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 10), "the picker again")
        XCTAssertTrue(project("carrier").isSelected, "the draft's project is ticked")
        project("api-core").tap()
        XCTAssertTrue(app.staticTexts["What shall we do in api-core?"].waitForExistence(timeout: 10))
        XCTAssertEqual(box.value as? String, "Keep these words")
    }

    func testBackReturnsToTheListWithTheDraftKeptAndResumed() {
        launch()
        openPicker()
        pick("carrier")
        write("Half a thought")
        app.navigationBars.buttons.firstMatch.tap()
        let draft = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Half a thought")).firstMatch
        XCTAssertTrue(draft.waitForExistence(timeout: 15), "the draft is on the list")
        draft.tap()
        XCTAssertTrue(app.staticTexts["What shall we do in carrier?"].waitForExistence(timeout: 15))
        XCTAssertEqual(box.value as? String, "Half a thought")
    }

    func testTheRoundButtonOnSettingsPushesTheChatOnThatTabAndBackReturns() {
        launch(tab: "settings")
        openPicker()
        pick("carrier")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Settings"].waitForExistence(timeout: 10), "back on Settings")
    }

    func testAServersPageOffersItsProjectsAlone() {
        launch(tab: "servers")
        let server = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Work Mac")).firstMatch
        XCTAssertTrue(server.waitForExistence(timeout: 20))
        server.tap()
        let start = app.navigationBars.buttons["New session"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        XCTAssertTrue(project("docs").waitForExistence(timeout: 10))
        XCTAssertFalse(project("carrier").exists, "another server's project")
        XCTAssertFalse(app.navigationBars["New session"].buttons["Host"].exists, "nothing to narrow")
        pick("docs")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(start.waitForExistence(timeout: 10), "back on the server's page")
    }

    func testNewSessionOnBranchFromASessionsCardOpensTheEmptyChat() {
        launch(["--fixture-session", "Route changes on Linux", "--fixture-chat-info"])
        let start = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "New session")).matching(NSPredicate(format: "label != %@", "New session")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 30))
        start.tap()
        XCTAssertTrue(app.staticTexts["What shall we do in carrier?"].waitForExistence(timeout: 15))
    }

    func testACancelledPreparationGivesTheMessageBackOnTheSameScreen() {
        launch(["--fixture-session", "Prepare the release notes"])
        let cancel = app.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 30))
        cancel.tap()
        XCTAssertTrue(chatTitle.waitForExistence(timeout: 15), "the screen is a new session's again")
        XCTAssertEqual(box.value as? String, "Prepare the release notes")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Sessions"].waitForExistence(timeout: 10), "back is the list")
    }
}
