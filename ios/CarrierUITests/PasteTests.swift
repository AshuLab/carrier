import XCTest

/// Paste in the message box: a picture becomes a file of the message, and words still go to the field.
@MainActor final class PasteTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testAPictureIsAttachedAndWordsAreWritten() {
        let app = XCUIApplication()
        app.launchArguments = ["--fixture", "--fixture-session", "Release 0.36.0"]
        app.launch()
        let box = app.textFields["Message"]
        XCTAssertTrue(box.waitForExistence(timeout: 20))
        box.tap()

        UIPasteboard.general.image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { UIColor.red.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 40, height: 40)) }
        paste(in: box, app)
        let cross = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remove Image'"))
        XCTAssertTrue(cross.firstMatch.waitForExistence(timeout: 5), "the picture is attached")

        UIPasteboard.general.string = "hello"
        paste(in: box, app)
        XCTAssertEqual(box.value as? String, "hello")
        XCTAssertEqual(cross.count, 1, "words attach nothing")
    }

    private func paste(in box: XCUIElement, _ app: XCUIApplication) {
        box.press(forDuration: 1.2)
        let paste = app.menuItems["Paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 5), "the menu offers Paste")
        paste.tap()
    }
}
