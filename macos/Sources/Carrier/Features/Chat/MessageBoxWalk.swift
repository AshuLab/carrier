import AppKit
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
        // a file still going up has its chip in the box: the walk would take the chip away from the upload
        guard sent.isEmpty == false, waitingForFiles == false else { return false }
        // the text is about to be swapped: a dictation would go on writing into the message of the walk
        dictation.stop(ownedBy: dictationOwner)
        let starting = walk.walking == false
        guard let older = walk.older(text: text, sent: sent) else {
            // at the oldest message the rail gives a nudge; with text that no message starts like, a note says so; a screen reader is told either way
            if walk.walking {
                nudges += 1
                announce(Copy.chatRecallOldest())
            } else {
                misses += 1
                announce(Copy.chatRecallNoMatch())
            }
            return true
        }
        if starting { held = HeldDraft(files: attachments, pastes: pastes) }
        walkTo(older, caretAtEnd: false)
        announceStep()
        return true
    }

    /// Down: the next message, or what was in the box when the walk began, past the newest.
    func walkNewer() -> Bool {
        guard walk.walking else { return false }
        dictation.stop(ownedBy: dictationOwner)
        guard let newer = walk.newer() else { return false }
        if walk.walking {
            walkTo(newer, caretAtEnd: true)
            announceStep()
        } else {
            leaveWalk(with: newer)
        }
        return true
    }

    /// A message of the walk goes into the box as it was written: its text, its pasted texts as cards and its files as chips, and the caret at its start after
    /// Up and at its end after Down, so the key that was pressed can be pressed again.
    func walkTo(_ message: String, caretAtEnd: Bool) {
        let withFiles = splitAttachments(message)
        let split = splitPastes(withFiles.text)
        withAnimation(.smooth(duration: 0.2)) {
            attachments = withFiles.paths.map { sentFile(at: $0, host: host, carrierFolder: carrier) }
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

    /// The person changed the files or the pasted texts of the box while a message of the walk was in it: the walk ends there, the message with what it
    /// went with is the draft now, and what the box held before is added after it.
    func endWalk() {
        guard walk.walking else { return }
        walk.reset()
        mergeHeld()
    }

    /// What the box held when the walk began, put after the files and texts that are in it now; none of them twice.
    func mergeHeld() {
        guard let kept = held else { return }
        held = nil
        withAnimation(.smooth(duration: 0.2)) {
            attachments += kept.files.filter { file in attachments.contains { $0.id == file.id } == false }
            pastes += kept.pastes.filter { pasted in pastes.contains { $0.text == pasted.text } == false }
        }
    }

    /// What a screen reader is told at each step of the walk: how far back it is (the box itself reads the message).
    func announceStep() {
        guard let place = walk.place else { return }
        announce(place.back == 0 ? Copy.chatRecallLatest() : Copy.chatRecallBack(count: place.back))
    }

    func announce(_ words: String) {
        guard NSWorkspace.shared.isVoiceOverEnabled else { return }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: words, .priority: NSAccessibilityPriorityLevel.low.rawValue])
    }
}
