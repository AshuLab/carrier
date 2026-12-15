import AppKit
import CarrierCore
import SwiftUI

/// What the box held when a walk through the messages sent began: the walk puts the files of each message in their place and brings these back.
struct HeldDraft {
    var files: [AttachedFile]
}

/// How many pages of older events one Up reads when none of them has a message to walk to.
private let pagesPerUp = 10

extension MessageBox {
    /// Up with the caret on the first line: the message before, with the files it went with. With no message sent and none older to read, Up does what it always did.
    func walkOlder() -> Bool {
        let sent = history()
        // a file still going up has its chip in the box: the walk would take the chip away from the upload
        guard waitingForFiles == false, sent.isEmpty == false || hasOlderHistory() else { return false }
        // the text is about to be swapped: a dictation would go on writing into the message of the walk
        dictation.stop(ownedBy: dictationOwner)
        let starting = walk.walking == false
        guard let older = walk.older(text: text, sent: sent) else {
            // at the oldest message held (or with none held, or none that starts like the text) the session may hold older ones, in its file or its host: they are read and the walk goes on
            if walk.walking || hasOlderHistory() {
                // an Up while the older events are being read waits for that read and does not ask for another
                if readingOlder == false { Task { await walkOlderRead() } }
                return true
            }
            // with text that no message starts like, a note says so; a screen reader is told
            misses += 1
            announce(Copy.chatRecallNoMatch())
            return true
        }
        if starting { held = HeldDraft(files: attachments) }
        walkTo(older, caretAtEnd: false)
        announceStep()
        return true
    }

    /// Up with nothing older held to walk to: older events are read, a page at a time, until the walk has a message to go to (with text typed before the walk, the first that starts like it),
    /// and the walk goes there. It reads `pagesPerUp` pages at most, so a rare prefix does not read a whole transcript: the next Up goes on.
    /// When there is none, the rail gives a nudge and a screen reader hears the oldest message; when the host did not answer, it is told so.
    private func walkOlderRead() async {
        readingOlder = true
        defer { readingOlder = false }
        let starting = walk.walking == false
        announce(Copy.chatRecallReading())
        var pages = 0
        while pages < pagesPerUp, starting || walk.walking {
            guard await loadOlderHistory() else { break }
            pages += 1
            let sent = history()
            if walk.walking { walk.extend(sent: sent) }
            if let older = walk.older(text: text, sent: sent) {
                if starting { held = HeldDraft(files: attachments) }
                walkTo(older, caretAtEnd: false)
                announceStep()
                return
            }
        }
        // the cap was reached while the host still answers: the next Up reads on
        guard pages < pagesPerUp, starting || walk.walking else { return }
        nudges += 1
        announce(hasOlderHistory() ? Copy.chatRecallFailed() : Copy.chatRecallOldest())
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

    /// A message of the walk goes into the box as it was written: its text, with its pasted texts as cards where they were, and its files as chips, and the caret at its start after
    /// Up and at its end after Down, so the key that was pressed can be pressed again.
    func walkTo(_ message: String, caretAtEnd: Bool) {
        let withFiles = splitAttachments(message)
        withAnimation(.smooth(duration: 0.2)) {
            attachments = withFiles.paths.map { sentFile(at: $0, host: host, carrierFolder: carrier) }
        }
        walk.rewritten(as: withFiles.text)
        text = withFiles.text
        cursor = caretAtEnd ? withFiles.text.utf16.count : 0
    }

    /// The walk ends with what was in the box before it: its text and files.
    func leaveWalk(with draft: String) {
        if let held {
            withAnimation(.smooth(duration: 0.2)) { attachments = held.files }
        }
        held = nil
        text = draft
        cursor = draft.utf16.count
    }

    /// The person changed the files of the box while a message of the walk was in it: the walk ends there, the message with what it
    /// went with is the draft now, and what the box held before is added after it.
    func endWalk() {
        guard walk.walking else { return }
        walk.reset()
        mergeHeld()
    }

    /// What the box held when the walk began, put after the files that are in it now; none of them twice.
    func mergeHeld() {
        guard let kept = held else { return }
        held = nil
        withAnimation(.smooth(duration: 0.2)) {
            attachments += kept.files.filter { file in attachments.contains { $0.id == file.id } == false }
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
