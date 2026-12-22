import CarrierCore
import CarrierUI
import SwiftUI

/// A problem the person is told of, as a notice like the others and not a plain coloured line: warning for what is theirs to solve (wait, interrupt, choose
/// again, a name that cannot be used), error for what failed. `init(text:)` is the host's own sentence under a title of ours, and `init(sentences:)` splits
/// one sentence into title and detail (`splitNotice`).
struct ProblemNotice: View {
    let title: String
    let detail: String?
    var failed = false
    var symbol: AppIcon?

    init(title: String, detail: String?, failed: Bool = false, symbol: AppIcon? = nil) {
        (self.title, self.detail, self.failed, self.symbol) = (title, detail, failed, symbol)
    }

    init(text: String, failed: Bool = false) {
        self.init(title: failed ? Copy.chatProblemReadFailed() : Copy.chatProblemFailed(), detail: text, failed: failed)
    }

    init(sentences text: String, failed: Bool = false) {
        let parts = splitNotice(text)
        self.init(title: parts.title, detail: parts.detail, failed: failed)
    }

    var body: some View {
        AlertView(failed ? .error : .warning, icon: symbol, title: title, line: detail)
    }
}

/// An archived session is read only: a notice with Resume, which takes it out of the archive.
struct ArchivedSessionNotice: View {
    let resume: () -> Void

    var body: some View {
        // two lines at most: with no limit this detail made the whole window lay out taller than it is, the notice below its edge
        AlertView(icon: .archive, title: archivedSessionNotice().title, line: archivedSessionNotice().detail, action: (Copy.sessionResume(), resume))
            .detailLines(2)
    }
}

/// An idle session whose folder was deleted with its project: it stays as history and cannot go on.
struct FolderGoneNotice: View {
    var body: some View {
        AlertView(icon: .trash, title: folderGoneNotice().title, line: folderGoneNotice().detail)
    }
}

/// A session whose agent is not running: what it means and what a message does, above the box.
struct ClosedSessionNotice: View {
    /// Whether the person already chose something that will apply when the session wakes.
    let chosen: Bool

    var body: some View {
        AlertView(icon: .sleep, title: closedSessionNotice().title, line: chosen ? closedSessionNotice().chosen : closedSessionNotice().detail)
    }
}
