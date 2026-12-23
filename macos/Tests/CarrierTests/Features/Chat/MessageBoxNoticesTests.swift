import AppKit
import CarrierCore
import SwiftUI
import XCTest
@testable import Carrier

@MainActor
final class MessageBoxNoticesTests: XCTestCase {
    private final class Words { var said: String? }

    private func box(_ words: Words, dictation: DictationController? = nil) -> MessageBox<Text> {
        let dictation = dictation ?? DictationController(registry: RecognizerRegistry(), capture: ScriptedCapture())
        return MessageBox(
            text: .constant(""), attachments: .constant([]), placeholder: "", canSend: false, focus: .constant(false),
            dictationOwner: "box", dictation: dictation, uploads: idleUploads, host: "far", folderRefusal: "Folders stay here. Attach files instead.",
            attachNotice: Binding(get: { words.said }, set: { words.said = $0 }), send: {}
        ) { Text("Claude Code") }
    }

    func testARefusedFolderIsSaidUntilAFileIsAccepted() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("carrier-notice-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("a.txt")
        try Data("a".utf8).write(to: file)
        let held = HeldFiles()
        let words = Words()
        var subject = box(words)
        subject.uploads = AttachmentUploads(box: held, carrierFolder: "/nowhere") { nil }

        _ = subject.attach([folder])
        XCTAssertEqual(words.said, "Folders stay here. Attach files instead.")
        XCTAssertTrue(held.files.isEmpty)

        words.said = nil
        _ = subject.attach([folder, file])
        XCTAssertNotNil(words.said)

        held.files = []
        _ = subject.attach([file])
        XCTAssertNil(words.said)
    }

    func testTheNoticesDoNotGrowTheBox() {
        let failing = DictationController(registry: RecognizerRegistry(), capture: ScriptedCapture())
        failing.session.refuse(DictationFailure("No input device"), for: "box")
        let quiet = Words()
        let loud = Words()
        loud.said = "Folders stay here. Attach files instead."
        func height(_ view: MessageBox<Text>) -> CGFloat { NSHostingView(rootView: view.frame(width: 600)).fittingSize.height }
        XCTAssertEqual(height(box(loud, dictation: failing)), height(box(quiet)))
    }
}

@MainActor private final class HeldFiles: AttachmentBox { var files: [AttachedFile] = [] }
