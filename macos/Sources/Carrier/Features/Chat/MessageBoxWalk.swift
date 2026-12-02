import CarrierCore
import SwiftUI

/// What the box held when a walk through the messages sent began: the walk puts the files and pasted texts of each message in their place and brings these back.
struct HeldDraft {
    var files: [AttachedFile]
    var pastes: [PastedEntry]
}

extension MessageBox {
    /// Up with the caret on the first line: the message before, with the files and pasted texts it went with. With no message sent, Up does what it always did.
    func walkOlder() -> Bool {
        let sent = history()
        guard sent.isEmpty == false else { return false }
        let starting = walk.walking == false
        guard let older = walk.older(text: text, sent: sent) else {
            // at the oldest message the rail gives a nudge; with text that no message starts like, a note says so
            if walk.walking { nudges += 1 } else { misses += 1 }
            return true
        }
        if starting { held = HeldDraft(files: attachments, pastes: pastes) }
        walkTo(older, caretAtEnd: false)
        return true
    }

    /// Down: the next message, or what was in the box when the walk began, past the newest.
    func walkNewer() -> Bool {
        guard let newer = walk.newer() else { return false }
        if walk.walking { walkTo(newer, caretAtEnd: true) } else { leaveWalk(with: newer) }
        return true
    }

    /// A message of the walk goes into the box as it was written: its text, its pasted texts as cards and its files as chips, and the caret at its start after
    /// Up and at its end after Down, so the key that was pressed can be pressed again.
    func walkTo(_ message: String, caretAtEnd: Bool) {
        let withFiles = splitAttachments(message)
        let split = splitPastes(withFiles.text)
        withAnimation(.smooth(duration: 0.2)) {
            attachments = withFiles.paths.map { attachedFile(at: URL(fileURLWithPath: $0), carrierFolder: carrier) }
            pastes = split.pastes.map { PastedEntry(text: $0) }
        }
        walk.rewritten(as: split.text)
        text = split.text
        cursor = caretAtEnd ? split.text.utf16.count : 0
    }

    /// The walk ends with what was in the box before it: its text, files and pasted texts.
    func leaveWalk(with draft: String) {
        if let held {
            withAnimation(.smooth(duration: 0.2)) {
                attachments = held.files
                pastes = held.pastes
            }
        }
        held = nil
        text = draft
        cursor = draft.utf16.count
    }

}
