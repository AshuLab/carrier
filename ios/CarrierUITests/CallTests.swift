import XCTest

/// A call in every room there is: an iPhone and an iPad upright and on their side, and an iPhone Duo as it folds. Its pictures are kept.
@MainActor final class CallTests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        if let hinge = XCUIDevice.shared.hinge {
            hinge.angle = 0
            // the other screen takes over a moment after the hinge
            try await Task.sleep(for: .seconds(2))
        }
    }

    override func tearDown() async throws { try await setUp() }

    func testACallFitsAndStaysAsTheScreenChanges() {
        open("speaking")
        keep("alone")
        app.buttons["Show what Carrier says"].tap()
        XCTAssertTrue(app.buttons["Hide what Carrier says"].waitForExistence(timeout: 3))
        keep("words")
        change()
        XCTAssertTrue(app.buttons["Hide what Carrier says"].waitForExistence(timeout: 5), "the same call goes on, as it was")
        keep("words, changed")
        app.buttons["Hide what Carrier says"].tap()
        keep("alone, changed")
        app.buttons["Show the message box"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["Message"].firstMatch.waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Hang up"].isHittable)
        keep("writing, changed")
        open("asking")
        XCTAssertTrue(app.buttons["Allow"].isHittable && app.buttons["Hang up"].isHittable)
        keep("asking, changed")
    }

    func testAHalfFoldedPhoneKeepsTheFoldFree() throws {
        let hinge = try XCTUnwrapOrSkip(XCUIDevice.shared.hinge)
        hinge.angle = .pi / 2
        Thread.sleep(forTimeInterval: 2)
        open("speaking", "--fixture-call-words")
        keep("half folded")
        XCTAssertTrue(app.buttons["Hang up"].isHittable)
    }

    private func XCTUnwrapOrSkip<T>(_ value: T?) throws -> T {
        guard let value else { throw XCTSkip("needs an iPhone Duo") }
        return value
    }

    private func open(_ state: String, _ more: String...) {
        app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-open", "call", "--fixture-call", state] + more
        app.launch()
        XCTAssertTrue(app.buttons["Hang up"].waitForExistence(timeout: 20))
    }

    private func change() {
        if let hinge = XCUIDevice.shared.hinge { hinge.angle = .pi } else { XCUIDevice.shared.orientation = .landscapeLeft }
        Thread.sleep(forTimeInterval: 2.5)
    }

    private func keep(_ name: String) {
        Thread.sleep(forTimeInterval: 1.5)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        (shot.name, shot.lifetime) = (name, .keepAlways)
        add(shot)
    }
}
