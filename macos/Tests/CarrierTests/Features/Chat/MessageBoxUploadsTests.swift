import CarrierCore
import SwiftUI
import XCTest
@testable import Carrier

/// The message box and the files that are still going to the host: it does not send while one is, and sends once none is.
@MainActor
final class MessageBoxUploadsTests: XCTestCase {
    private func box(_ files: [AttachedFile], sent: @escaping () -> Void = {}) -> MessageBox<Text> {
        MessageBox(
            text: .constant("look at this"), attachments: .constant(files), pastes: .constant([]), placeholder: "", canSend: true, canSendWithText: true, focus: .constant(false),
            uploads: idleUploads, host: ServerChoice.thisMacID, send: sent
        ) { Text("Claude Code") }
    }

    func testTheBoxWaitsWhileAFileIsGoingAndStopsWaitingWhenItIsThere() {
        var going = AttachedFile(path: "/a/shot.png", kind: .image, size: 100)
        going.uploading = 40
        var done = going
        done.uploading = nil
        done.copy = HostCopy(id: "3f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f50", at: Date())
        XCTAssertTrue(box([going]).waitingForFiles)
        XCTAssertTrue(box([done, going]).waitingForFiles)
        XCTAssertFalse(box([done]).waitingForFiles)
        XCTAssertFalse(box([]).waitingForFiles)
        // a file that failed is not going: the message leaves it out and the chip says why
        var failed = going
        (failed.uploading, failed.problem) = (nil, .notUploaded)
        XCTAssertFalse(box([failed]).waitingForFiles)
    }
}
