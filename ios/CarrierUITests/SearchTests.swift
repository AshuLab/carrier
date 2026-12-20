import XCTest

/// The Sessions tab's search on the fixture servers: it opens when the pill is tapped, closes with the X and stays as the person left it.
/// A loop (closing opens it again, opening closes it) shows as more than one change in what `watch` records every 200 ms. How to run it is in `ios/AGENTS.md` (UI tests).
@MainActor final class SearchTests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ options: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-tab", "sessions"] + options
        app.launch()
        XCTAssertTrue(pill.waitForExistence(timeout: 20), "the pill is there")
        sleep(2)
    }

    /// The pill (the search button of the top bar) while the search is closed.
    private var pill: XCUIElement { app.buttons["Search"] }
    private var field: XCUIElement { app.searchFields.firstMatch }
    /// The glass X beside the open field.
    private var closeButton: XCUIElement { app.buttons["close"] }

    /// What of the search shows: the field and the keyboard, or the pill.
    private var state: String { field.exists && app.keyboards.count > 0 ? "open" : (pill.exists ? "pill" : "other") }

    /// Where the Snoozed row is, or -1.
    private var footY: Int {
        let foot = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Snoozed'")).firstMatch
        return foot.exists ? Int(foot.frame.minY) : -1
    }

    /// What the search went through in `seconds`, looked at every 200 ms: a loop is more than one entry.
    private func watch(_ seconds: Double) -> [String] {
        var changes: [String] = []
        let until = Date().addingTimeInterval(seconds)
        while Date() < until {
            if changes.last != state { changes.append(state) }
            usleep(200_000)
        }
        return changes
    }

    /// Opens and closes the search twice, with a letter typed or not.
    private func walk(typing: Bool) {
        for round in 1...2 {
            pill.tap()
            XCTAssertTrue(field.waitForExistence(timeout: 5), "round \(round): the field opens")
            XCTAssertEqual(watch(2), ["open"], "round \(round): open and stays open")
            if typing {
                field.typeText("a")
                XCTAssertEqual(watch(1), ["open"], "round \(round): typing keeps it open")
            }
            closeButton.tap()
            XCTAssertEqual(watch(4), ["pill"], "round \(round): closed and stays closed")
        }
    }

    func testTheSearchWithALetterOpensAndClosesAndStaysClosed() {
        launch()
        walk(typing: true)
    }

    func testAnEmptySearchOpensAndClosesAndStaysClosed() {
        launch()
        walk(typing: false)
    }

    /// A search kept with the Search key is offered as a recent one the next time the field is empty: that list comes and goes with the field.
    func testASearchWithRecentSearchesOpensAndClosesAndStaysClosed() {
        launch()
        pill.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("auth\n")
        sleep(1)
        closeButton.tap()
        XCTAssertEqual(watch(4), ["pill"], "closed after a kept search")
        walk(typing: false)
    }

    /// The X pressed while the keyboard is still rising.
    func testClosingRightAfterOpeningStaysClosed() {
        launch(["--fixture-no-sessions"])
        for round in 1...3 {
            pill.tap()
            XCTAssertTrue(closeButton.waitForExistence(timeout: 5), "round \(round): the X is there")
            closeButton.tap()
            XCTAssertEqual(watch(4), ["pill"], "round \(round): closed and stays closed")
        }
    }

    /// Snoozed and Archive are the last rows of the list (plain rows of the list itself; with no sessions they come right after the empty state), and the search opens and closes over them without moving them.
    func testSnoozedAndArchiveAreTheLastRowsAndStayWhereTheyAreAfterTheSearchCloses() {
        launch(["--fixture-no-sessions"])
        let archive = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Archive'")).firstMatch
        XCTAssertTrue(archive.exists, "the Archive row is there")
        XCTAssertGreaterThan(archive.frame.minY, CGFloat(footY), "Archive follows Snoozed")
        let before = footY
        walk(typing: false)
        XCTAssertEqual(footY, before, "the rows are where they were")
        XCTAssertEqual(watch(2), ["pill"], "and the search stays closed")
    }
}
