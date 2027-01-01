import XCTest

/// A new session on the phone (`docs/ios/new-session.md`): the round button's sheet with one list of projects, the server selector and the `+`, the empty chat that a pick leaves the person on with its card, the branch sheet it opens and the server it
/// moves to, and sending, which turns it into the session's chat.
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

    private func element(_ label: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch }
    private func button(startingWith label: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch }
    /// The card's first row: the server the draft is on, its value.
    private var machine: XCUIElement { element("Host") }
    private var machineName: String { machine.value as? String ?? "" }

    private func pick(_ name: String) {
        XCTAssertTrue(project(name).waitForExistence(timeout: 20))
        project(name).tap()
        emptyChat(of: name)
    }

    /// A row of several servers, tapped on its own part: its middle can be a chip's, which picks that chip's server.
    private func pickAboveTheChips(_ name: String) {
        XCTAssertTrue(project(name).waitForExistence(timeout: 20))
        project(name).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        emptyChat(of: name)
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
        XCTAssertTrue(chatTitle.waitForExistence(timeout: 15), "the empty chat")
        XCTAssertTrue(app.staticTexts[name].firstMatch.waitForExistence(timeout: 15), "the name over the card")
        XCTAssertTrue(machine.waitForExistence(timeout: 15), "the card")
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
        XCTAssertEqual(machineName, "Mac Studio")
        app.navigationBars.buttons.firstMatch.tap()
        openPicker()
        pickAboveTheChips("web")
        XCTAssertEqual(machineName, "Work Mac")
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
        XCTAssertTrue(last.label.contains("Needs a token"), "as the Sessions tab says it: \(last.label)")
        XCTAssertTrue(last.frame.maxY <= search.frame.minY, "\(last.frame) under \(search.frame)")
    }

    func testPlusOpensTheEmptyChatOfASessionWithNoProject() {
        launch()
        openPicker()
        more("Scratch session")
        emptyChat(of: "Scratch")
        XCTAssertFalse(button(startingWith: "Current folder").exists, "the server alone")
        XCTAssertFalse(button(startingWith: "New worktree").exists)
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
        XCTAssertEqual(machineName, "Mac Studio")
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
        XCTAssertEqual(machineName, "Work Mac")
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
        XCTAssertEqual(machineName, "Work Mac")
    }

    func testTheCardAndItsWarningStayClearOfTheBoxWithTheKeyboardUp() {
        launch()
        openPicker()
        pick("carrier")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        let start = app.buttons["Branch of the folder"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        let warning = app.buttons["Use a worktree"]
        XCTAssertTrue(warning.waitForExistence(timeout: 10), "the folder has uncommitted files")
        XCTAssertTrue(warning.frame.maxY <= box.frame.minY, "\(warning.frame) under \(box.frame)")
        warning.tap()
        XCTAssertTrue(button(startingWith: "New worktree, carrier/").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Starts from"].exists)
    }

    func testAProjectThatIsNotGitHasTheServersRowAlone() {
        launch()
        openPicker()
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap()
        search.typeText("store")
        pick("storefront")
        XCTAssertFalse(button(startingWith: "Current folder").exists)
        XCTAssertFalse(app.buttons["Branch of the folder"].exists)
    }

    func testTheCardOpensTheBranchSheetAndAPickClosesIt() {
        launch()
        openPicker()
        pick("carrier")
        let row = button(startingWith: "Current folder")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.navigationBars["Branch"].waitForExistence(timeout: 10), "the sheet")
        XCTAssertTrue(app.navigationBars["Branch"].buttons["Fetch now"].exists)
        XCTAssertTrue(app.buttons["Local 3"].isSelected, "the folder's side")
        let worktree = app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", "New worktree")).firstMatch
        worktree.switches.firstMatch.tap()
        XCTAssertTrue(element("Worktree name").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Suggest another name"].exists)
        XCTAssertTrue(app.buttons["Remote 3"].isSelected)
        let branch = button(startingWith: "origin/fold-card")
        branch.tap()
        XCTAssertTrue(app.navigationBars["Branch"].waitForNonExistence(timeout: 5), "a pick closes the sheet")
        XCTAssertEqual(app.buttons["Starts from"].value as? String, "origin/fold-card")
        app.buttons["Starts from"].tap()
        XCTAssertTrue(app.navigationBars["Branch"].waitForExistence(timeout: 10))
        XCTAssertTrue(branch.isSelected)
        XCTAssertTrue(branch.frame.minY < button(startingWith: "origin/main").frame.minY, "the chosen one is first")
        app.navigationBars["Branch"].buttons["Close"].tap()
        XCTAssertTrue(app.navigationBars["Branch"].waitForNonExistence(timeout: 5))
    }

    func testTheBranchSearchRidesAboveTheKeyboardAndNarrowsTheList() {
        launch()
        openPicker()
        pick("carrier")
        button(startingWith: "Current folder").tap()
        let search = app.textFields["Search branches"]
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("feed")
        XCTAssertTrue(button(startingWith: "feed-jump").waitForExistence(timeout: 5))
        XCTAssertTrue(button(startingWith: "release/").waitForNonExistence(timeout: 5))
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        XCTAssertTrue(search.frame.maxY <= keyboard.frame.minY, "the search rides above the keyboard")
    }

    func testTheCardMovesTheDraftToAnotherMachineWithWhatWasWritten() {
        launch()
        openPicker()
        pickAboveTheChips("web")
        XCTAssertEqual(machineName, "Work Mac")
        write("Keep these words")
        machine.tap()
        let other = button(startingWith: "Mac Studio")
        XCTAssertTrue(other.waitForExistence(timeout: 5), "the machines that have the project")
        other.tap()
        // a tap while the menu still opens is lost, and the menu stays
        if other.waitForNonExistence(timeout: 3) == false { other.tap() }
        let moved = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND value == %@", "Host", "Mac Studio")).firstMatch
        XCTAssertTrue(moved.waitForExistence(timeout: 10))
        XCTAssertEqual(box.value as? String, "Keep these words")
    }

    func testARefusalIsSaidUnderTheCardAndKeepsTheMessage() {
        launch()
        openPicker()
        pick("billing")
        XCTAssertTrue(app.buttons["Branch of the folder"].waitForExistence(timeout: 10))
        write("Try this")
        app.buttons["Send"].tap()
        let refused = app.staticTexts["That folder cannot be read"]
        XCTAssertTrue(refused.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["The session could not start"].exists)
        XCTAssertTrue(refused.frame.maxY <= box.frame.minY, "\(refused.frame) under \(box.frame)")
        XCTAssertEqual(box.value as? String, "Try this")
    }

    func testSendingTurnsTheEmptyChatIntoTheSessionAndTheBoxStaysWhereItIs() {
        launch()
        openPicker()
        pick("carrier")
        XCTAssertEqual(chatTitle.label, "New session, Not sent", "the card says where, the bar does not say it again")
        write("Fix the rounding")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        let send = app.buttons["Send"]
        let before = send.frame
        send.tap()
        XCTAssertTrue(app.navigationBars.buttons["More"].waitForExistence(timeout: 15), "the session's …")
        XCTAssertTrue(machine.waitForNonExistence(timeout: 5), "the card left")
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
        emptyChat(of: "api-core")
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
        emptyChat(of: "carrier")
        XCTAssertEqual(box.value as? String, "Half a thought")
    }

    func testTheRoundButtonOnProjectsPushesTheChatOnThatTabAndBackReturns() {
        launch(tab: "projects")
        openPicker()
        pick("carrier")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Projects"].waitForExistence(timeout: 10), "back on Projects")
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
        emptyChat(of: "carrier")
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
