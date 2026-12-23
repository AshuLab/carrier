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

    private var search: XCUIElement { app.textFields["Search projects"] }

    private func narrow(to server: String) {
        app.navigationBars["New session"].buttons["Host"].tap()
        app.buttons[server].firstMatch.tap()
    }

    /// A row of the `+`, which says its title and then its line.
    private func more(_ title: String) {
        let plus = app.buttons["More ways to start"]
        XCTAssertTrue(plus.waitForExistence(timeout: 20))
        plus.tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), title)
        row.tap()
    }

    /// The question of which machine, asked while every server is shown.
    private func choose(machine: String) {
        XCTAssertTrue(app.staticTexts["On which machine?"].waitForExistence(timeout: 5))
        app.buttons[machine].firstMatch.tap()
    }

    private func emptyChat(of name: String) {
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
        XCTAssertTrue(app.buttons["Work Mac, web"].exists, "a project of two servers says both")
        XCTAssertTrue(app.buttons["Mac Studio, web"].exists)
        narrow(to: "Work Mac")
        XCTAssertTrue(project("carrier").waitForNonExistence(timeout: 5), "another server's project is gone")
        XCTAssertTrue(project("docs").exists)
        XCTAssertTrue(project("web").exists)
        XCTAssertFalse(app.buttons["Work Mac, web"].exists, "one server, no chips")
    }

    func testAChipPicksThatMachineAndTheRowTheLastUsed() {
        launch()
        openPicker()
        let chip = app.buttons["Mac Studio, web"]
        XCTAssertTrue(chip.waitForExistence(timeout: 20))
        chip.tap()
        emptyChat(of: "web")
        XCTAssertTrue(chatTitle.label.contains("Mac Studio"), chatTitle.label)
        app.navigationBars.buttons.firstMatch.tap()
        openPicker()
        pick("web")
        XCTAssertTrue(chatTitle.label.contains("Work Mac"), chatTitle.label)
    }

    func testSearchingFindsAProjectAndGrowsTheSheet() {
        launch()
        openPicker()
        let part = app.navigationBars["New session"].frame.minY
        search.tap()
        search.typeText("store")
        XCTAssertTrue(project("storefront").waitForExistence(timeout: 5))
        XCTAssertTrue(project("carrier").waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["New session"].frame.minY < part, "the sheet grew to the whole screen")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        XCTAssertTrue(search.frame.maxY <= keyboard.frame.minY, "the search rides above the keyboard")
        XCTAssertTrue(app.buttons["More ways to start"].isHittable)
    }

    func testTheListScrollsClearOfTheFloatingSearch() {
        launch()
        openPicker()
        XCTAssertTrue(project("carrier").waitForExistence(timeout: 20))
        for _ in 0..<5 { app.swipeUp() }
        let last = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Home server")).firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 5), "the last notice")
        XCTAssertTrue(last.frame.maxY <= search.frame.minY, "\(last.frame) under \(search.frame)")
    }

    func testPlusOpensTheEmptyChatOfASessionWithNoProject() {
        launch()
        openPicker()
        more("Scratch session")
        XCTAssertTrue(app.staticTexts["A new empty folder, not a project, kept for a few days."].waitForExistence(timeout: 15))
        XCTAssertTrue(chatTitle.label.contains("Scratch"))
    }

    func testOpenFolderAsksTheMachineAndTakesAFolderFoundByGoingIn() {
        launch()
        openPicker()
        more("Open folder")
        choose(machine: "Mac Studio")
        XCTAssertTrue(app.navigationBars["Home"].waitForExistence(timeout: 10), "the server's home")
        let code = app.buttons["code"]
        XCTAssertTrue(code.waitForExistence(timeout: 10))
        code.tap()
        XCTAssertTrue(app.navigationBars["code"].waitForExistence(timeout: 10))
        let use = app.buttons["Use “dotfiles”"]
        XCTAssertTrue(use.waitForExistence(timeout: 10))
        use.tap()
        emptyChat(of: "dotfiles")
        XCTAssertTrue(chatTitle.label.contains("Mac Studio"), chatTitle.label)
    }

    func testOpenFolderTakesTheFolderShownFromTheButtonAtTheFoot() {
        launch()
        openPicker()
        narrow(to: "Work Mac")
        more("Open folder")
        let tools = app.buttons["tools"]
        XCTAssertTrue(tools.waitForExistence(timeout: 10), "no question: one server is shown")
        tools.tap()
        XCTAssertTrue(app.navigationBars["tools"].waitForExistence(timeout: 10))
        app.buttons["Use “tools”"].tap()
        emptyChat(of: "tools")
        XCTAssertTrue(chatTitle.label.contains("Work Mac"), chatTitle.label)
    }

    func testNewProjectAsksTheMachineAndAName() {
        launch()
        openPicker()
        more("New project")
        choose(machine: "Work Mac")
        let name = app.textFields["Name of the new project"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        let use = app.buttons["Use this project"]
        XCTAssertFalse(use.isEnabled, "no name yet")
        name.typeText("kite-lab")
        XCTAssertTrue(use.wait(for: \.isEnabled, toEqual: true, timeout: 10))
        use.tap()
        emptyChat(of: "kite-lab")
        XCTAssertTrue(chatTitle.label.contains("Work Mac"), chatTitle.label)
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
