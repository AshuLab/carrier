import Foundation
@testable import CarrierCore

/// What the notification tests share: states of the app made small, and a centre that writes down what it was given.
enum Note {
    static func epic(_ issue: Int, _ status: PanelEpic.Status = .running, reason: String? = nil, repo: String = "a/b") -> PanelEpic {
        PanelEpic(
            repo: repo, issue: issue, status: status, stage: .ship, round: nil, maxReviews: 3, blockers: 0, stageSince: 0,
            lastActivityAt: nil, issueUrl: "https://example.test/\(issue)", prUrl: nil, lastError: nil, needsHumanReason: reason,
            slices: nil, executionId: nil
        )
    }

    static func ready(_ issue: Int, pr: Int? = nil, repo: String = "a/b") -> PanelSnapshot.DoneEpic {
        .init(repo: repo, issue: issue, prNumber: pr, finishedAt: nil, executionId: nil)
    }

    static func snapshot(_ epics: [PanelEpic] = [], done: [PanelSnapshot.DoneEpic] = [], problem: String? = nil, watched: [PanelSnapshot.Watched]? = nil) -> PanelSnapshot {
        var made = PanelSnapshot(
            now: 0, slots: .init(busy: 0, total: 2), queue: [], epics: epics, startedAt: 0, repos: 1, nextCheckAt: nil,
            problem: problem, paused: false, done: done
        )
        made.watched = watched
        return made
    }

    static func watched(_ repo: String, ok: Bool = true, error: String? = nil) -> PanelSnapshot.Watched {
        let agent = PanelSnapshot.Agent(harness: "claude", model: "sonnet", provider: nil)
        return .init(repo: repo, lastCheckedAt: 0, ok: ok, error: error, agents: .init(author: agent, reviewer: agent))
    }

    static func running(_ snapshot: PanelSnapshot) -> ConnectionState { .running(snapshot) }

    static func session(_ id: String, _ state: SessionState, archived: Bool = false, failure: SessionStop? = nil, childrenWaiting: Int = 0) -> SessionRow {
        SessionRow(id: id, title: "Session \(id)", workspace: "w", agent: "a", state: state, updatedAt: Date(timeIntervalSince1970: 0), archived: archived, failure: failure, childrenWaiting: childrenWaiting)
    }

    static let start = Date(timeIntervalSince1970: 1_000_000)
    static func after(_ minutes: Double) -> Date { start.addingTimeInterval(minutes * 60) }

    /// A day's hour and minute, for the quiet hours.
    static func at(_ hour: Int, _ minute: Int = 0) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date(timeIntervalSince1970: 1_800_000_000))!
    }
}

/// A centre that keeps what it was given, whole.
final class RecordingCentre: NotificationCentre {
    var posted: [AppNotification] = []
    var titles: [[String]] = []
    func post(_ notifications: [AppNotification]) {
        posted += notifications
        titles.append(notifications.map(\.title))
    }
    func sendTest() {}
    var sounds: [Bool] { posted.map(\.sound) }
    var quiets: [Bool] { posted.map(\.quiet) }
}

/// A clock a test moves.
final class TestClock {
    var now: Date
    init(_ now: Date = Note.start) { self.now = now }
    func callAsFunction() -> Date { now }
}
