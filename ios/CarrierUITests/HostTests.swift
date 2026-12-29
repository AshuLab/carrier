import XCTest

/// Naming another host in a message: the list, the tag, the question and its outcomes.
@MainActor final class HostTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    private let question = "Let agents on Mac Studio use Work Mac?"

    private func open(_ arguments: [String]) -> (XCUIApplication, XCUIElement) {
        let app = XCUIApplication()
        app.launchArguments = ["--fixture"] + arguments
        app.launch()
        let box = app.textFields["Message"]
        XCTAssertTrue(box.waitForExistence(timeout: 20))
        return (app, box)
    }

    private func row(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
    }

    /// Types `words` and takes the host from the Hosts tab of the `@` list.
    private func name(_ host: String, after words: String, in app: XCUIApplication, _ box: XCUIElement) {
        box.tap()
        box.typeText(words + " @")
        let tab = app.buttons["Hosts"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10), "the list has the hosts")
        tab.tap()
        // right after a launch the host may still be connecting, listed and not to be taken
        let answering = row(app, "\(host), Remote host")
        XCTAssertTrue(answering.waitForExistence(timeout: 20))
        answering.tap()
    }

    private func keep(_ name: String) {
        sleep(1)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func tag(_ app: XCUIApplication, _ host: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Remote host' AND value == %@", host)).firstMatch
    }

    private func said(_ app: XCUIApplication, _ words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == 'You' AND value CONTAINS %@", words)).firstMatch
    }

    func testTheListTagsAHostAndSendingAsksBeforeAnythingGoes() {
        let (app, box) = open(["--fixture-session", "Release 0.36.0"])
        box.tap()
        box.typeText("Build the release on @")
        XCTAssertTrue(app.buttons["Hosts"].waitForExistence(timeout: 10))
        app.buttons["Hosts"].tap()
        XCTAssertTrue(row(app, "Work Mac").waitForExistence(timeout: 10))
        XCTAssertTrue(row(app, "Work Mac").isEnabled)
        XCTAssertFalse(row(app, "build-box").isEnabled, "a host that does not answer cannot be taken")
        keep("01-list-with-hosts")
        row(app, "Work Mac").tap()
        XCTAssertEqual(box.value as? String, "Build the release on @Work Mac ")
        XCTAssertTrue(tag(app, "Work Mac").waitForExistence(timeout: 5), "the tag is said to VoiceOver")
        keep("02-tag-in-the-box")

        app.buttons["Send"].tap()
        let alert = app.alerts[question]
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        XCTAssertTrue(alert.staticTexts["Agents on Mac Studio get full use of Work Mac, with the permissions set there."].exists)
        XCTAssertTrue(alert.buttons["Allow"].exists && alert.buttons["Send Without Access"].exists && alert.buttons["Cancel"].exists)
        keep("03-question")
        XCTAssertTrue(app.descendants(matching: .any)["Checking access to the host…"].exists, "the box is held, and says why")
        alert.buttons["Cancel"].tap()
        XCTAssertEqual(box.value as? String, "Build the release on @Work Mac ", "Cancel sends nothing")

        app.buttons["Send"].tap()
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        alert.buttons["Allow"].tap()
        XCTAssertTrue(said(app, "Build the release on Remote host Work Mac").waitForExistence(timeout: 15), "the sent message says its tag")
        keep("04-tag-in-the-transcript")

        // allowed now: a second message is not asked about
        name("Work Mac", after: "Test it on", in: app, box)
        app.buttons["Send"].tap()
        XCTAssertTrue(said(app, "Test it on Remote host Work Mac").waitForExistence(timeout: 15))
        XCTAssertFalse(alert.exists)
    }

    func testAHostTheServerCannotReachIsSaidAndTheMessageGoes() {
        let (app, box) = open(["--fixture-session", "Fix the login redirect"])
        name("Mac Studio", after: "Run it on", in: app, box)
        app.buttons["Send"].tap()
        let asked = app.alerts["Let agents on Work Mac use Mac Studio?"]
        XCTAssertTrue(asked.waitForExistence(timeout: 10))
        asked.buttons["Allow"].tap()
        let failed = app.alerts["Agents on Work Mac can’t use Mac Studio"]
        XCTAssertTrue(failed.waitForExistence(timeout: 10))
        keep("05-host-that-cannot-be-reached")
        failed.buttons["OK"].tap()
        XCTAssertTrue(said(app, "Run it on Remote host Mac Studio").waitForExistence(timeout: 15))
    }

    func testANewSessionAsksTooAndTheAppGoingAwaySettlesItWithNothingSent() {
        let (app, box) = open(["--fixture-new", "carrier"])
        name("Work Mac", after: "Build it on", in: app, box)
        app.buttons["Send"].tap()
        let alert = app.alerts[question]
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        keep("06-new-session-question")

        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        XCTAssertTrue(app.buttons["Send"].waitForExistence(timeout: 10))
        XCTAssertFalse(alert.exists, "the question is settled")
        XCTAssertEqual(box.value as? String, "Build it on @Work Mac ", "nothing was sent")

        app.buttons["Send"].tap()
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        alert.buttons["Send Without Access"].tap()
        XCTAssertTrue(said(app, "Build it on Remote host Work Mac").waitForExistence(timeout: 15))
        keep("07-new-session-sent")
    }
}
