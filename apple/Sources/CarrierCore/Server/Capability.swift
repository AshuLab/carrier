import Foundation

/// The optional requests an engine can answer. A name this app does not know is dropped, so a newer engine never breaks an older app. The sessions service announces none: every host runs the version of the app (docs/adr/server/0069).
public enum Capability: String, CaseIterable, Codable, Sendable {
    case sessions, events, epic, files, fileDiff, availableRepos, availableReposPaged, resumeEpic, resumeFromStage, resumeReviewerOptions, resumeWithAnswer, waitForQuota, refreshEpic, stopWhenFinished, recoverEpic, dismissEpic, reload
    /// The engine says on this connection when something it shows changed.
    case subscribe
    /// No request: the engine leaves alone an issue another host has claimed.
    case claims
}
