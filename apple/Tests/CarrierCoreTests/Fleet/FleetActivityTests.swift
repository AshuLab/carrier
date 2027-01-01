#if os(macOS)
import AppKit
#endif
import Foundation
import Testing

@testable import CarrierCore

// What the Fleet activity shows, from a snapshot and a time: each step of the epic of `fleet-activity.json`, the file `--fixture-live-activity` moves through.

/// A snapshot with these epics running and `queue` waiting.
func fleetSnapshot(_ epics: [[String: Any]], queue: [[String: Any]] = [], stopping: Bool = false) throws -> PanelSnapshot {
    let base: [String: Any] = ["now": 0, "startedAt": 0, "repos": 1, "paused": false, "slots": ["busy": 1, "total": 3], "done": [Any](), "stopping": stopping]
    return try decodeSnapshot(JSONSerialization.data(withJSONObject: base.merging(["epics": epics, "queue": queue]) { $1 }))
}

func fleetEpic(_ fields: [String: Any] = [:]) -> [String: Any] {
    [
        "repo": "acme/tienda-web", "issue": 128, "title": "One-step checkout", "status": "running", "stage": "ship", "maxReviews": 5, "blockers": 0, "stageSince": 1000,
        "issueUrl": "https://github.com/acme/tienda-web/issues/128",
    ].merging(fields) { $1 }
}

@Suite struct FleetActivityTests {
    private let noon = Date(timeIntervalSince1970: 1_800_000_000)

    private func lead(_ snapshot: PanelSnapshot, _ language: (bundle: Bundle, locale: Locale) = english) throws -> FleetActivityContent.Epic {
        try #require(fleetActivity(snapshot, now: noon, bundle: language.bundle, locale: language.locale)).content.lead
    }

    private func moments() throws -> [PanelSnapshot] {
        try FixtureServer.fleetActivitySnapshots(testPaths().fixtures.path).map { try decodeSnapshot(JSONSerialization.data(withJSONObject: $0)) }
    }

    #if os(macOS)
    /// macOS cuts the text beside the camera: a 94 point one was drawn whole on 27.3, a 117 point one ("Construcción 3/5") was not.
    @Test func noClosedTextIsCutByMacOSInEitherLanguage() throws {
        let many = try fleetSnapshot([fleetEpic(["slices": ["done": 12, "total": 20]])])
        for language in [english, spanish] {
            for snapshot in try moments().dropLast() + [many] {
                let step = try lead(snapshot, language).step
                #expect((step as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 14, weight: .semibold)]).width <= 94, "\(step)")
            }
        }
    }
    #endif

    @Test func eachMomentHasItsClosedTextItsNarrowFormItsColourAndItsLine() throws {
        let moments = try moments()
        let shown = try moments.dropLast().map { try lead($0) }
        #expect(shown.map(\.step) == ["Triage", "Refine", "Build", "Build 3/5", "Review 1", "Fixing", "Review 2", "Final"])
        #expect(shown.map(\.narrow) == [
            .symbol("line.3.horizontal.decrease"), .symbol("pencil"), .symbol("hammer.fill"), .count("3/5"), .symbol("eye.fill"), .symbol("wrench.adjustable.fill"), .symbol("eye.fill"),
            .symbol("magnifyingglass"),
        ])
        #expect(shown.allSatisfy { $0.tone == .working })
        #expect(shown.map(\.line) == [
            "Deciding whether it can be done without you", "Settling what changes and what does not", "Making the change", "Building the epic: 3 of 5 slices done",
            "Looking at the pull request", "Fixing the 2 changes", "Checking the 2 fixes", "Looking at the whole pull request",
        ])
        // the last one has only a queue
        #expect(fleetActivity(try #require(moments.last), now: noon) == nil)
    }

    @Test func itSpeaksSpanish() throws {
        let shown = try moments().dropLast().map { try lead($0, spanish) }
        #expect(shown.map(\.step) == ["Triaje", "Refinamiento", "Construcción", "Constr. 3/5", "Revisión 1", "Arreglando", "Revisión 2", "Final"])
        #expect(shown.map(\.line).prefix(4) == ["Decide si puede hacerse sin ti", "Precisa qué se cambia y qué no", "Hace el cambio", "Construye el epic: 3 de 5 slices listos"])
    }

    /// The timeline reads more than the snapshot; what it says of the agent at work is the same line.
    @Test func itsLineIsTheOneOfTheEpicsTimeline() throws {
        let agent = PanelSnapshot.Agent(harness: "claude", model: "m")
        let blockers = ["a", "b"].map { EpicReply.Blocker(title: $0, mark: "open", approximate: false) }
        let reply = EpicReply(stages: [], rounds: [.init(round: 1, reviewer: agent, verdict: "changes_requested", blockers: blockers, commits: [])], slices: [], worktrees: [])
        func session(_ stage: String, _ round: Int?, _ status: String) -> SessionsReply.Session {
            .init(executionId: "\(stage) \(round ?? 0)", stage: stage, role: "author", round: round, agent: agent, status: status, startedAt: 1)
        }
        for snapshot in try moments().dropLast() {
            let epic = try #require(snapshot.epics.first)
            let now = session(epic.preparing ?? (epic.lead == true ? "lead" : epic.stage!.rawValue), epic.round, "running")
            // newest first
            let steps = epicTimeline(.active(epic), sessions: SessionsReply(sessions: [now, session("review", 1, "finished")]), reply: reply, now: 2, bundle: english.bundle, locale: english.locale)
            #expect(try lead(snapshot).line == steps.flatMap(\.agents).first(where: \.working)?.says)
        }
    }

    @Test func closedItNamesNoProjectAndNoEpic() throws {
        for snapshot in try moments().dropLast() {
            let epic = try lead(snapshot)
            let closed = [epic.step, "\(epic.narrow)"].joined(separator: " ")
            for name in ["tienda", "acme", "128", "checkout"] { #expect(closed.contains(name) == false) }
        }
    }

    @Test func aBuildThatSaysNoSlicesYetIsOneOfASingleIssue() throws {
        #expect(try lead(fleetSnapshot([fleetEpic(["slices": ["done": 0, "total": 0]])])).step == "Build")
        // reserved and not in a stage yet
        #expect(try lead(fleetSnapshot([fleetEpic(["stage": NSNull()])])).step == "Build")
    }

    @Test func whatTheLeadReviewerAskedForIsAFixToo() throws {
        let epic = try lead(fleetSnapshot([fleetEpic(["stage": "fix", "leadFix": true, "round": 2, "blockers": 1])]))
        #expect((epic.step, epic.line) == ("Fixing", "Fixing the change"))
    }

    /// After an approval with suggestions the builder gets a pass for them: the snapshot has no count, so the line has no number.
    @Test func aFixWithNoBlockersWorksOnTheSuggestions() throws {
        let snapshot = try fleetSnapshot([fleetEpic(["stage": "fix", "round": 1, "blockers": 0])])
        #expect(try lead(snapshot).step == "Fixing")
        #expect(try lead(snapshot).line == "Working on the suggestions")
        #expect(try lead(snapshot, spanish).line == "Atiende las sugerencias")
    }

    @Test func withSeveralItIsTheOneThatEnteredItsStepLast() throws {
        let snapshot = try fleetSnapshot([fleetEpic(["stageSince": 5]), fleetEpic(["issue": 9, "title": "Newer", "stageSince": 9, "stage": "review", "round": 1]), fleetEpic(["stageSince": 7])])
        #expect(try lead(snapshot).title == "Newer")
    }

    @Test func anEpicThatIsNotRunningIsNotShown() throws {
        #expect(fleetActivity(try fleetSnapshot([fleetEpic(["status": "needs_human", "needsHumanKind": "timeout"])]), now: noon) == nil)
        #expect(fleetActivity(try fleetSnapshot([], queue: [["repo": "acme/web", "issue": 1]]), now: noon) == nil)
    }

    @Test func aTitleTooLongForTheSystemIsCutAtAWholeCharacter() throws {
        for character in ["a", "ñ", "👩‍👩‍👧‍👦", "\""] {
            let snapshot = try fleetSnapshot([fleetEpic(["title": String(repeating: character, count: 5000), "repo": "acme/" + String(repeating: character, count: 5000)])])
            let content = try #require(fleetActivity(snapshot, now: noon)).content
            #expect(try JSONEncoder().encode(content).count < 4096)
            #expect(content.lead.title.hasSuffix(character + "…"))
        }
        #expect(try lead(fleetSnapshot([fleetEpic()])).title == "One-step checkout")
        #expect(try lead(fleetSnapshot([fleetEpic(["title": ""])])).title == "tienda-web #128")
    }

    @Test func itIsBelievedForFourHoursWithNoNews() throws {
        #expect(fleetActivity(try fleetSnapshot([fleetEpic()]), now: noon)?.staleAt == noon.addingTimeInterval(4 * 3600))
    }
}
