#if os(macOS)
import AppKit
#endif
import Foundation
import Testing

@testable import CarrierCore

// What the Fleet activity shows, from a snapshot and a time: each moment of the epic of `fleet-activity.json`, the file `--fixture-live-activity` moves through.

/// A snapshot with these epics running and `queue` waiting.
func fleetSnapshot(_ epics: [[String: Any]], queue: [[String: Any]] = [], done: [[String: Any]] = [], paused: Bool = false, stopping: Bool = false, sessions: [[String: Any]] = []) throws -> PanelSnapshot {
    let base: [String: Any] = ["now": 0, "startedAt": 0, "repos": 1, "paused": paused, "slots": ["busy": 1, "total": 3], "done": done, "stopping": stopping, "sessions": sessions]
    return try decodeSnapshot(JSONSerialization.data(withJSONObject: base.merging(["epics": epics, "queue": queue]) { $1 }))
}

/// An epic that stopped at `at`, in seconds since 1970.
func stoppedEpic(_ kind: String?, at: TimeInterval = 0, _ fields: [String: Any] = [:]) -> [String: Any] {
    fleetEpic(["status": "needs_human", "needsHumanKind": kind ?? NSNull(), "finishedAt": Int(at * 1000)].merging(fields) { $1 })
}

func doneEpic(at: TimeInterval, _ fields: [String: Any] = [:]) -> [String: Any] {
    ["repo": "acme/tienda-web", "issue": 130, "title": "Done one", "prNumber": 131, "finishedAt": Int(at * 1000)].merging(fields) { $1 }
}

func fleetEpic(_ fields: [String: Any] = [:]) -> [String: Any] {
    [
        "repo": "acme/tienda-web", "issue": 128, "title": "One-step checkout", "status": "running", "stage": "ship", "maxReviews": 5, "blockers": 0, "stageSince": 1000,
        "issueUrl": "https://github.com/acme/tienda-web/issues/128",
    ].merging(fields) { $1 }
}

@Suite struct FleetActivityTests {
    private let noon = Date(timeIntervalSince1970: 1_800_000_000)

    /// 08:00 in the morning at `noon`.
    private func clock(_ language: (bundle: Bundle, locale: Locale) = english) -> TimeFormat { TimeFormat(hours: .h24, locale: language.locale, timeZone: .gmt) }

    private func activity(_ snapshot: PanelSnapshot, after seconds: TimeInterval = 0, _ language: (bundle: Bundle, locale: Locale) = english, past: FleetActivityPast = FleetActivityPast()) -> FleetActivity? {
        fleetActivity(snapshot, now: noon.addingTimeInterval(seconds), past: past, time: clock(language), bundle: language.bundle, locale: language.locale)
    }

    private func lead(_ snapshot: PanelSnapshot, after seconds: TimeInterval = 0, _ language: (bundle: Bundle, locale: Locale) = english) throws -> FleetActivityContent.Epic {
        try #require(activity(snapshot, after: seconds, language)).content.lead
    }

    /// The epic of the file in each of its moments, which came at `noon`.
    private func moments() throws -> [PanelSnapshot] {
        try FixtureServer.fleetActivitySnapshots(testPaths().fixtures.path).map {
            try decodeSnapshot(JSONSerialization.data(withJSONObject: FixtureServer.moved($0, to: noon.epochMilliseconds)))
        }
    }

    private var at: TimeInterval { noon.timeIntervalSince1970 }

    #if os(macOS)
    /// macOS cuts the text beside the camera: a 94 point one was drawn whole on 27.3, a 117 point one ("Construcción 3/5") was not.
    @Test func noClosedTextIsCutByMacOSInEitherLanguage() throws {
        let many = try fleetSnapshot([fleetEpic(["slices": ["done": 12, "total": 20]])])
        for language in [english, spanish] {
            let paused = try fleetSnapshot([stoppedEpic("usage_limit", at: at, ["resumeAt": Int((at + 60) * 1000)])], paused: true)
            let days = try fleetSnapshot([stoppedEpic("usage_limit", at: at, ["resumeAt": Int((at + 300 * 86_400) * 1000)])])
            let late = try fleetSnapshot([stoppedEpic("usage_limit", at: at, ["resumeAt": Int((at + 4 * 3600 + 3000) * 1000)])])
            for hours in [ClockHours.h24, .h12] {
                let time = TimeFormat(hours: hours, locale: language.locale, timeZone: .gmt)
                for snapshot in try moments().dropLast() + [many, paused, days, late] {
                    let step = try #require(fleetActivity(snapshot, now: noon, time: time, bundle: language.bundle, locale: language.locale)).content.lead.step
                    #expect((step as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 14, weight: .semibold)]).width <= 94, "\(step)")
                }
            }
        }
    }
    #endif

    @Test func eachMomentHasItsClosedTextItsNarrowFormItsColourAndItsLine() throws {
        let moments = try moments()
        let shown = try moments.dropLast().map { try lead($0) }
        #expect(shown.map(\.step) == ["Triage", "Refine", "Build", "Build 3/5", "Review 1", "Fixing", "Review 2", "Final", "Ready", "Needs you", "Needs you", "Failed", "10:00"])
        #expect(shown.map(\.narrow) == [
            .symbol("line.3.horizontal.decrease"), .symbol("pencil"), .symbol("hammer.fill"), .count("3/5"), .symbol("eye.fill"), .symbol("wrench.adjustable.fill"), .symbol("eye.fill"),
            .symbol("magnifyingglass"), .symbol("checkmark.seal.fill"), .symbol("exclamationmark.triangle.fill"), .symbol("exclamationmark.triangle.fill"), .symbol("xmark.octagon.fill"),
            .symbol("hourglass"),
        ])
        #expect(shown.map(\.tone) == Array(repeating: .working, count: 8) + [.ready, .needsYou, .needsYou, .failed, .waiting])
        #expect(shown.map(\.line) == [
            "Deciding whether it can be done without you", "Settling what changes and what does not", "Making the change", "Building the epic: 3 of 5 slices done",
            "Looking at the pull request", "Fixing the 2 changes", "Checking the 2 fixes", "Looking at the whole pull request",
            "Pull request #130 is waiting for you to test it", "The builder needs your answer", "The reviewer and the builder do not agree",
            "The agent failed every time", "No quota · Goes on at 10:00",
        ])
        // the question is what is read first
        #expect(shown.map(\.title) == Array(repeating: "One-step checkout", count: 9) + ["Save the card for next time?"] + Array(repeating: "One-step checkout", count: 3))
        // the last one has only a queue
        #expect(fleetActivity(try #require(moments.last), now: noon) == nil)
    }

    @Test func itSpeaksSpanish() throws {
        let shown = try moments().dropLast().map { try lead($0, after: 0, spanish) }
        #expect(shown.map(\.step) == ["Triaje", "Refinamiento", "Construcción", "Constr. 3/5", "Revisión 1", "Arreglando", "Revisión 2", "Final", "Listo", "Te necesita", "Te necesita", "Falló", "10:00"])
        #expect(shown.map(\.line).prefix(4) == ["Decide si puede hacerse sin ti", "Precisa qué se cambia y qué no", "Hace el cambio", "Construye el epic: 3 de 5 slices listos"])
        #expect(shown.map(\.line).suffix(5) == [
            "El pull request #130 espera que lo pruebes", "El constructor necesita tu respuesta", "El revisor y el constructor no se ponen de acuerdo",
            "El agente falló todas las veces", "Sin cuota · Sigue a las 10:00",
        ])
    }

    /// The timeline reads more than the snapshot; what it says of the agent at work is the same line.
    @Test func itsLineIsTheOneOfTheEpicsTimeline() throws {
        let agent = PanelSnapshot.Agent(harness: "claude", model: "m")
        let blockers = ["a", "b"].map { EpicReply.Blocker(title: $0, mark: "open", approximate: false) }
        let reply = EpicReply(stages: [], rounds: [.init(round: 1, reviewer: agent, verdict: "changes_requested", blockers: blockers, commits: [])], slices: [], worktrees: [])
        func session(_ stage: String, _ round: Int?, _ status: String) -> SessionsReply.Session {
            .init(executionId: "\(stage) \(round ?? 0)", stage: stage, role: "author", round: round, agent: agent, status: status, startedAt: 1)
        }
        for snapshot in try moments() where snapshot.epics.first?.status == .running {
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
        #expect(try lead(snapshot, after: 0, spanish).line == "Atiende las sugerencias")
    }

    @Test func withSeveralItIsTheOneThatEnteredItsStepLast() throws {
        let snapshot = try fleetSnapshot([fleetEpic(["stageSince": 5]), fleetEpic(["issue": 9, "title": "Newer", "stageSince": 9, "stage": "review", "round": 1]), fleetEpic(["stageSince": 7])])
        #expect(try lead(snapshot).title == "Newer")
    }

    // MARK: its steps

    private func steps(_ fields: [String: Any]) throws -> FleetActivityContent.Steps { try #require(lead(fleetSnapshot([fleetEpic(fields)])).steps) }

    /// Triage and Refine only while it is in them; the last one always to come is Ready.
    @Test func eachMomentOfAnEpicThatRunsHasItsSteps() throws {
        let shown = try moments().dropLast().map { try lead($0).steps }
        #expect(shown.map { $0.map { [$0.done, $0.toCome] } } == [[0, 3], [0, 3], [0, 2], [0, 2], [1, 1], [1, 2], [2, 1], [3, 1]] + Array(repeating: nil, count: 5))
        #expect(shown.compactMap { $0 }.map(\.slices) == [nil, nil, nil, .init(done: 3, total: 5), nil, nil, nil, nil])
        #expect(shown.compactMap { $0 }.allSatisfy { $0.since == noon })
    }

    @Test func finalIsAStepOnlyWithALeadReviewer() throws {
        let agent = ["harness": "claude", "model": "m"]
        let (without, with) = (["author": agent, "reviewer": agent], ["author": agent, "reviewer": agent, "lead": agent])
        for (fields, count) in [(["preparing": "triage"], 3), ([:], 2), (["stage": "review", "round": 1], 1)] as [([String: Any], Int)] {
            #expect(try steps(fields.merging(["agents": without]) { $1 }).toCome == count)
            #expect(try steps(fields.merging(["agents": with]) { $1 }).toCome == count + 1)
        }
        // in it, and back from it to the builder
        for fields in [["stage": "review", "round": 2, "lead": true], ["stage": "fix", "round": 2, "leadFix": true, "blockers": 1]] as [[String: Any]] {
            #expect(try [steps(fields).done, steps(fields).toCome] == [3, 1])
        }
    }

    /// The next review looks at the fixes; the suggestions of an approval and the last review allowed have none after them.
    @Test func aFixHasAnotherReviewAfterItOnlyWhenThereIsSomethingToCheck() throws {
        #expect(try steps(["stage": "fix", "round": 1, "blockers": 2]).toCome == 2)
        #expect(try steps(["stage": "fix", "round": 1, "blockers": 0]).toCome == 1)
        #expect(try steps(["stage": "fix", "round": 5, "blockers": 2]).toCome == 1)
    }

    @Test func aSingleIssueAndAnotherStepHaveNoSlices() throws {
        #expect(try steps(["slices": ["done": 0, "total": 0]]).slices == nil)
        #expect(try steps(["slices": ["done": 5, "total": 5], "stage": "review", "round": 1]).slices == nil)
        #expect(try steps(["slices": ["done": 5, "total": 5], "preparing": "refine"]).slices == nil)
    }

    /// The bar and the page of the epic name the same steps.
    @Test func itsStepsAreTheOnesOfTheEpicsTimeline() throws {
        let agent = PanelSnapshot.Agent(harness: "claude", model: "m")
        func session(_ stage: String, _ round: Int?, at: Int, _ status: String = "finished", _ outcome: String? = nil) -> SessionsReply.Session {
            .init(executionId: "\(stage) \(at)", stage: stage, role: "author", round: round, agent: agent, status: status, startedAt: at, finishedAt: at + 1, result: outcome.map { .init(outcome: $0, summary: "") })
        }
        for snapshot in try moments() {
            guard let epic = snapshot.epics.first, epic.status == .running else { continue }
            var past: [SessionsReply.Session] = []
            if epic.stage != .ship { past.append(session("ship", nil, at: 1)) }
            if epic.stage == .fix || (epic.round ?? 1) > 1 { past.append(session("review", 1, at: 2, "finished", "changes_requested")) }
            if epic.lead == true { past.append(session("review", 2, at: 3, "finished", "completed")) }
            let timeline = epicTimeline(.active(epic), sessions: SessionsReply(sessions: past.reversed()), reply: nil, now: 9, bundle: english.bundle, locale: english.locale)
            let steps = try #require(lead(snapshot).steps)
            #expect(timeline.map(\.state) == Array(repeating: .done, count: steps.done) + [.current] + Array(repeating: .toCome, count: steps.toCome))
        }
    }

    /// The system counts the time from a date, so the same news later are the same value and nothing is sent.
    @Test func theTimeInTheStepNeedsNoUpdate() throws {
        let snapshot = try fleetSnapshot([fleetEpic(["stageSince": Int((at - 90) * 1000)])])
        #expect(try lead(snapshot).steps?.since == noon.addingTimeInterval(-90))
        #expect(activity(snapshot)?.content == activity(snapshot, after: 3600)?.content)
        #expect(activity(snapshot)?.changesAt == nil)
    }

    @Test func voiceOverSaysTheStepAndHowMuchIsDone() throws {
        #expect(try moments().dropLast().map { try lead($0).spoken } == [
            "Triage, 0 of 4 steps done", "Refine, 0 of 4 steps done", "Build, 0 of 3 steps done", "Building the epic: 3 of 5 slices done, 0 of 3 steps done", "Review 1, 1 of 3 steps done",
            "Fixing, 1 of 4 steps done", "Review 2, 2 of 4 steps done", "Final review, 3 of 5 steps done", "Ready for test", "Needs you", "Needs you", "Failed", "No quota · Goes on at 10:00",
        ])
        #expect(try lead(moments()[3], after: 0, spanish).spoken == "Construye el epic: 3 de 5 slices listos, 0 de 3 pasos hechos")
    }

    /// Beside other epics a time alone does not say that it is the quota's, nor of what it is when the provider had an error.
    @Test func aWaitSaysInItsRowWhatItWaitsFor() throws {
        let quota = stoppedEpic("usage_limit", at: at, ["issue": 9, "resumeAt": Int((at + 3600) * 1000)])
        let error = stoppedEpic("usage_limit", at: at - 1, ["issue": 10, "resumeAt": Int((at + 3600) * 1000), "needsHumanParams": ["cause": "serverError"]])
        let several = try #require(activity(fleetSnapshot([fleetEpic(["stageSince": Int((at + 1) * 1000)]), quota, error]))?.content.several)
        #expect(several.rows.map(\.step) == ["No quota", "Waiting"])
        #expect(several.rows.map(\.spoken) == ["No quota · Goes on at 09:00", "Goes on at 09:00"])
        #expect(try lead(fleetSnapshot([quota, error])).rowStep == "No quota")
    }

    #if os(macOS)
    /// With other epics behind, the cause of a failure has one line, and the narrowest view macOS made was 240 wide, 40 of them its margins.
    @Test(arguments: ["retries_exhausted", "timeout", "auth", "workspace", "pr_invalid", "skill_missing", "engine_error", "reviewers_failed"]) func theCauseOfAFailureIsNeverCut(kind: String) throws {
        let codes: [[String: Any]] = kind == "auth" ? [[:], ["needsHumanCode": "epic.stop.authProfileRemoved"], ["needsHumanCode": "epic.stop.auth", "needsHumanParams": ["detail": "401"]]] : [[:]]
        for (language, code) in [english, spanish].flatMap({ language in codes.map { (language, $0) } }) {
            let line = try lead(fleetSnapshot([stoppedEpic(kind, at: at, code)]), after: 0, language).line
            let width = (line as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 15)]).width
            #expect(width <= 234, "\(line): \(width)")
        }
    }
    #endif

    /// The question takes the place of the title on the screen, and VoiceOver still has to say whose it is.
    @Test func onlyOneThatAsksCarriesItsOwnTitleBesideTheQuestion() throws {
        #expect(try moments().dropLast().map { try lead($0).asker } == Array(repeating: nil, count: 9) + ["One-step checkout", nil, nil, nil])
        #expect(try lead(fleetSnapshot([stoppedEpic("agent_needs_human", at: at, ["title": "", "needsHumanReason": "Save the card?"])])).asker == "tienda-web #128")
        #expect(try lead(fleetSnapshot([stoppedEpic("agent_needs_human", at: at)])).asker == nil)
        let long = try lead(fleetSnapshot([stoppedEpic("agent_needs_human", at: at, ["title": String(repeating: "ñ", count: 900), "needsHumanReason": "Save the card?"])]))
        #expect(try #require(long.asker).utf8.count <= 120)
    }

    @Test func itCarriesTheSettingThatTellsStatesApartByShape() throws {
        let snapshot = try fleetSnapshot([fleetEpic()])
        for byShape in [true, false] { #expect(fleetActivity(snapshot, now: noon, byShape: byShape)?.content.lead.steps?.byShape == byShape) }
    }

    // MARK: several

    /// What leads after each of these news, a second apart.
    private func leads(_ news: [[[String: Any]]]) throws -> [String] {
        var past = FleetActivityPast()
        return try news.enumerated().map { second, epics in
            let snapshot = try fleetSnapshot(epics)
            past.hear(snapshot, now: noon.addingTimeInterval(TimeInterval(second)))
            return try #require(activity(snapshot, after: TimeInterval(second), past: past)).content.lead.title
        }
    }

    private func epic(_ name: String, since: TimeInterval = -100, _ fields: [String: Any] = [:]) -> [String: Any] {
        fleetEpic(["issue": name.utf8.reduce(0) { $0 * 31 + Int($1) }, "title": name, "stageSince": Int((at + since) * 1000)].merging(fields) { $1 })
    }

    @Test(arguments: ["step", "round", "slices", "lead", "preparing"]) func theOneThatChangedLastLeadsAndStays(what: String) throws {
        let changes: [String: ([String: Any], [String: Any])] = [
            "step": (["stage": "ship"], ["stage": "review", "round": 1]), "round": (["stage": "review", "round": 1], ["stage": "review", "round": 2]),
            "slices": (["slices": ["done": 1, "total": 5]], ["slices": ["done": 2, "total": 5]]), "lead": (["stage": "review", "round": 1], ["stage": "review", "round": 1, "lead": true]),
            "preparing": (["preparing": "triage"], ["preparing": "refine"]),
        ]
        let (before, after) = try #require(changes[what])
        // b entered its step last, then a changes with the time of its step as it was
        let (a, b) = (epic("a", since: -100, before), epic("b", since: -50))
        #expect(try leads([[a, b], [epic("a", since: -100, after), b], [b, epic("a", since: -100, after)]]) == ["b", "a", "a"])
    }

    @Test func otherNewsOfAnEpicAreNoAdvance() throws {
        let (a, b) = (epic("a"), epic("b", since: -50))
        // a retry begins the same step again
        #expect(try leads([[a, b], [epic("a", since: 1, ["lastError": "x", "blockers": 3, "lastActivityAt": 9]), b]]) == ["b", "b"])
    }

    @Test func twoThatChangeInTheSameNewsGiveOneSteadyAnswer() throws {
        let review: [String: Any] = ["stage": "review", "round": 1]
        let (a, b) = (epic("a", since: 0.5, review), epic("b", since: 0.6, review))
        #expect(try leads([[epic("a"), epic("b")], [a, b], [b, a], [a, b]]).suffix(3) == ["b", "b", "b"])
        // the slices have no time of their own, and here the steps began at once
        func at(_ name: String, _ done: Int) -> [String: Any] { epic(name, ["slices": ["done": done, "total": 5]]) }
        #expect(try leads([[at("a", 1), at("b", 1)], [at("b", 2), at("a", 2)], [at("a", 2), at("b", 2)]]) == ["a", "a", "a"])
    }

    /// An engine that starts again knows the slices only after its first check of GitHub.
    @Test func theSlicesAnEngineHasNotReadYetAreNoAdvance() throws {
        let (known, unknown) = (epic("a", ["slices": ["done": 2, "total": 5]]), epic("a"))
        let b = epic("b", since: -50)
        #expect(try leads([[known, b], [unknown, b], [known, b]]) == ["b", "b", "b"])
        #expect(try leads([[unknown, b], [known, b], [epic("a", ["slices": ["done": 3, "total": 5]]), b]]) == ["b", "b", "a"])
    }

    @Test func oneThatComesOrGoesOnOrIsReadyLeads() throws {
        let b = epic("b", since: -50)
        #expect(try leads([[b], [b, epic("a")]]) == ["b", "a"])
        #expect(try leads([[stoppedEpic("timeout", at: at - 9000, ["issue": 1, "title": "a"]), b], [epic("a", ["issue": 1]), b]]) == ["b", "a"])
        var past = FleetActivityPast()
        past.hear(try fleetSnapshot([epic("a", ["issue": 130]), b]), now: noon)
        let ready = try fleetSnapshot([b], done: [doneEpic(at: at + 1)])
        past.hear(ready, now: noon.addingTimeInterval(1))
        #expect(activity(ready, after: 1, past: past)?.content.lead.step == "Ready")
    }

    @Test func eachEpicIsARowWithItsStepThreeAtMostAndTheRestAreCounted() throws {
        let epics = [epic("a", since: -1), epic("b", since: -2, ["stage": "review", "round": 2]), epic("c", since: -3, ["slices": ["done": 1, "total": 4]]), epic("d", since: -4), epic("e", since: -5)]
        func several(_ count: Int, _ language: (bundle: Bundle, locale: Locale) = english) throws -> FleetActivityContent.Several? { try #require(activity(fleetSnapshot(Array(epics.prefix(count))), after: 0, language)).content.several }
        #expect(try several(1) == nil)
        #expect(try several(2) == .init(count: 2, title: "2 epics", rows: [.init(title: "b", step: "Review 2", tone: .working, spoken: "Review 2, 2 of 4 steps done")], more: nil))
        #expect(try several(3)?.rows.map(\.step) == ["Review 2", "Build 1/4"])
        #expect(try several(3)?.more == nil)
        #expect(try several(5) == .init(count: 5, title: "5 epics", rows: [.init(title: "b", step: "Review 2", tone: .working, spoken: "Review 2, 2 of 4 steps done"), .init(title: "c", step: "Build 1/4", tone: .working, spoken: "Building the epic: 1 of 4 slices done, 0 of 3 steps done")], more: "… and 2 more"))
        #expect(try several(4, spanish)?.more == "… y 1 más")
        #expect(try several(4, spanish)?.rows.map(\.step) == ["Revisión 2", "Constr. 1/4"])
    }

    @Test func oneThatNeedsThePersonLeadsTheListWithItsQuestionAndCountsToo() throws {
        let asks = stoppedEpic("agent_needs_human", at: at - 9, ["issue": 1, "title": "asks", "needsHumanReason": "Save the card?"])
        let other = stoppedEpic("agent_needs_human", at: at - 99, ["issue": 2, "title": "asked before", "needsHumanReason": "And the address?"])
        let content = try #require(activity(fleetSnapshot([epic("a"), other, asks]))).content
        #expect((content.lead.title, content.lead.step, content.several?.count) == ("Save the card?", "Needs you", 3))
        // its button takes the room of the rows, and the others are counted
        #expect(content.lead.button?.title == "Answer in Carrier")
        #expect(content.several?.rows == [])
        #expect(content.several?.more == "… and 2 more")
    }

    @Test func oneThatIsReadyLeadsWithItsButtonTooAndOneBehindHasNone() throws {
        let ready = try #require(activity(fleetSnapshot([epic("a"), epic("b")], done: [doneEpic(at: at)]))).content
        #expect((ready.lead.button?.title, ready.place, ready.several?.more) == ("Open the pull request", "tienda-web", "… and 2 more"))
        #expect(ready.several?.rows == [])
        let behind = try #require(activity(fleetSnapshot([epic("a", since: -1), epic("b", since: -20)], done: [doneEpic(at: at - 9)]))).content
        #expect(behind.lead.button == nil)
        #expect(behind.place == "3 epics")
        #expect(behind.several?.rows.map(\.step) == ["Ready", "Build"])
    }

    /// A question does not say whose it is, and closed the count is still there.
    @Test(arguments: ["agent_needs_human", "review_limit", "timeout"]) func aListLedByOneThatWantsThePersonNamesItsRepository(kind: String) throws {
        let stop = stoppedEpic(kind, at: at, ["repo": "acme/billing", "issue": 1, "needsHumanReason": "Save the card?"])
        let content = try #require(activity(fleetSnapshot([epic("a"), stop, epic("b")]))).content
        #expect((content.place, content.several?.count) == ("billing", 3))
        #expect(try #require(activity(fleetSnapshot([stop]))).content.place == "billing")
    }

    @Test func aListOfEpicsThatGoOnSaysHowManyInPlaceOfTheRepository() throws {
        let waits = stoppedEpic("usage_limit", at: at, ["repo": "acme/billing", "issue": 1, "resumeAt": Int((at + 60) * 1000)])
        #expect(try #require(activity(fleetSnapshot([epic("a"), epic("b")]))).content.place == "2 epics")
        #expect(try #require(activity(fleetSnapshot([epic("a"), waits]))).content.place == "2 epics")
        #expect(try #require(activity(fleetSnapshot([epic("a"), epic("b")]), after: 0, spanish)).content.place == "2 epics")
        #expect(try #require(activity(fleetSnapshot([epic("a")]))).content.place == "tienda-web")
    }

    @Test func oneWhoseHourIsOverIsNotCounted() throws {
        let snapshot = try fleetSnapshot([stoppedEpic("timeout", at: at - 3000, ["issue": 1]), epic("a"), epic("b")])
        #expect(activity(snapshot)?.content.several?.count == 3)
        #expect(activity(snapshot, after: 600)?.content.several?.count == 2)
    }

    @Test func aQueueWithNothingUnderWayShowsNothing() throws {
        #expect(fleetActivity(try fleetSnapshot([], queue: [["repo": "acme/web", "issue": 1]]), now: noon) == nil)
    }

    @Test func aTitleTooLongForTheSystemIsCutAtAWholeCharacter() throws {
        for character in ["a", "ñ", "👩‍👩‍👧‍👦", "\""] {
            let snapshot = try fleetSnapshot([fleetEpic(["title": String(repeating: character, count: 5000), "repo": "acme/" + String(repeating: character, count: 5000)])])
            let content = try #require(fleetActivity(snapshot, now: noon)).content
            #expect(try JSONEncoder().encode(content).count < 4096)
            #expect(content.lead.title.hasSuffix(character + "…"))
            let many = try (1...5).map { fleetEpic(["issue": $0, "title": String(repeating: character, count: 5000), "repo": "acme/" + String(repeating: character, count: 5000)]) }
            #expect(try JSONEncoder().encode(#require(fleetActivity(fleetSnapshot(many), now: noon)).content).count < 4096)
            // the longest repository an address can name, and a button
            let (long, name) = (String(repeating: character, count: 5000), String(repeating: "a", count: 100))
            let asks = try fleetSnapshot(many + [stoppedEpic("agent_needs_human", at: at, ["repo": "\(name)/\(name)", "title": long, "needsHumanReason": long])])
            let asked = try #require(activity(asks, after: 0, spanish)).content
            #expect(asked.lead.button?.address == .epic(repo: "\(name)/\(name)", issue: 128))
            #expect(try JSONEncoder().encode(asked).count < 4096)
            let alone = try #require(activity(fleetSnapshot([stoppedEpic("timeout", at: at, ["repo": "\(name)/\(name)", "title": long])]))).content
            #expect(try JSONEncoder().encode(alone).count < 4096)
        }
        let question = try fleetSnapshot([stoppedEpic("agent_needs_human", at: at, ["needsHumanReason": String(repeating: "Which\n\n\"one\"? ", count: 900)])])
        #expect(try JSONEncoder().encode(#require(activity(question)).content).count < 4096)
        #expect(try lead(question).title.hasPrefix("Which \"one\"? Which"))
        #expect(try lead(fleetSnapshot([fleetEpic()])).title == "One-step checkout")
        #expect(try lead(fleetSnapshot([fleetEpic(["title": ""])])).title == "tienda-web #128")
    }

    // MARK: what it opens

    @Test func onlyWhatWantsSomethingOfThePersonHasAButton() throws {
        let shown = try moments().dropLast().map { try lead($0).button }
        let epic = FleetAddress.epic(repo: "acme/tienda-web", issue: 128)
        func button(_ title: String, _ address: FleetAddress) -> FleetActivityContent.Button { .init(title: title, address: address) }
        #expect(shown == Array(repeating: nil, count: 8) + [
            button("Open the pull request", .pullRequest(repo: "acme/tienda-web", issue: 128)), button("Answer in Carrier", epic), button("Open in Carrier", epic), button("Open in Carrier", epic), nil,
        ])
        #expect(try moments().dropLast().compactMap { try lead($0, after: 0, spanish).button?.title } == ["Abrir el pull request", "Responder en Carrier", "Abrir en Carrier", "Abrir en Carrier"])
    }

    @Test func readyWithNoPullRequestOpensTheEpic() throws {
        let button = try lead(fleetSnapshot([], done: [doneEpic(at: at, ["prNumber": NSNull()])])).button
        #expect(button == .init(title: "Open in Carrier", address: .epic(repo: "acme/tienda-web", issue: 130)))
    }

    @Test func aClickOutsideTheButtonOpensTheEpicItShowsOrFleetWithSeveral() throws {
        for snapshot in try moments().dropLast() { #expect(try #require(activity(snapshot)).content.address == .epic(repo: "acme/tienda-web", issue: 128)) }
        let several = try fleetSnapshot([fleetEpic(), stoppedEpic("timeout", at: at, ["issue": 7])])
        #expect(activity(several)?.content.address == .home)
        #expect(activity(several)?.content.lead.button?.address == .epic(repo: "acme/tienda-web", issue: 7))
        // the stop leaves after its hour, and one is left
        #expect(activity(several, after: 3600)?.content.address == .epic(repo: "acme/tienda-web", issue: 128))
    }

    // MARK: the ones that stopped, wait or ended

    @Test func aQuotaStopThatWaitsForTheChoiceNeedsThePersonAndARetryRuns() throws {
        let choice = try lead(fleetSnapshot([stoppedEpic("usage_limit", at: at, ["quotaBackAt": Int((at + 3600) * 1000)])]))
        #expect((choice.step, choice.tone, choice.line) == ("Needs you", .needsYou, "The account has no quota until 09:00"))
        #expect(try lead(fleetSnapshot([stoppedEpic("usage_limit", at: at)])).line == "The account has no quota")
        let retry = try lead(fleetSnapshot([fleetEpic(["retryAt": Int((at + 60) * 1000), "lastError": "api_error"])]))
        #expect((retry.step, retry.tone) == ("Build", .working))
    }

    @Test func aStopWithNothingToSayStillSaysThatItWaits() throws {
        for kind in [nil, "agent_needs_human", "a_kind_of_tomorrow"] {
            let epic = try lead(fleetSnapshot([stoppedEpic(kind, at: at)]))
            #expect((epic.step, epic.title, epic.line) == ("Needs you", "One-step checkout", "It stopped and is waiting for you"))
        }
        #expect(try lead(fleetSnapshot([stoppedEpic("triage_human", at: at, ["needsHumanReason": "go to GitHub"])])).line == "Triage left a decision for you.")
        #expect(try lead(fleetSnapshot([stoppedEpic("lead_limit", at: at)])).line == "The lead reviewer and the builder do not agree")
    }

    @Test func needsYouGoesBeforeFailedAndFailedBeforeTheOthers() throws {
        let (asks, older, failed) = (
            stoppedEpic("review_limit", at: at - 100, ["title": "asks"]), stoppedEpic("review_limit", at: at - 200, ["issue": 1, "title": "asked before"]), stoppedEpic("timeout", at: at - 10, ["issue": 2, "title": "failed"])
        )
        let runs = fleetEpic(["issue": 3, "title": "runs", "stageSince": Int((at - 1) * 1000)])
        #expect(try lead(fleetSnapshot([runs, failed, older, asks])).title == "asks")
        #expect(try lead(fleetSnapshot([runs, failed])).title == "failed")
        #expect(try lead(fleetSnapshot([runs, stoppedEpic("usage_limit", at: at - 5, ["resumeAt": Int((at + 60) * 1000)])], done: [doneEpic(at: at - 2)])).title == "runs")
        #expect(try lead(fleetSnapshot([runs], done: [doneEpic(at: at)])).step == "Ready")
    }

    /// Also for one that had stopped before the app opened: the hour counts from the stop.
    @Test(arguments: ["review_limit", "timeout"]) func aStopLeavesAnHourAfterItAndTheNextTakesItsPlace(kind: String) throws {
        let stop = stoppedEpic(kind, at: at - 3000)
        let both = try fleetSnapshot([stop, fleetEpic(["issue": 3, "title": "runs"])])
        #expect(try lead(both, after: 599).tone != .working)
        #expect(activity(both)?.changesAt == noon.addingTimeInterval(600))
        #expect(try lead(both, after: 600).title == "runs")
        #expect(activity(both, after: 600)?.changesAt == nil)
        #expect(activity(try fleetSnapshot([stop]), after: 600) == nil)
    }

    @Test func aWaitThatBecomesAChoiceCountsItsHourFromTheChange() throws {
        let snapshot = try fleetSnapshot([stoppedEpic("usage_limit", at: at - 5 * 3600)])
        var past = FleetActivityPast()
        past.hear(try fleetSnapshot([stoppedEpic("usage_limit", at: at - 5 * 3600, ["resumeAt": Int((at - 60) * 1000)])]), now: noon.addingTimeInterval(-60))
        past.hear(snapshot, now: noon)
        func shown(after seconds: TimeInterval) -> FleetActivity? { activity(snapshot, after: seconds, past: past) }
        // it may be a resume by hand on its way: what it said holds until it would have run
        #expect(shown(after: 44)?.content.lead.step == "No quota")
        #expect(shown(after: 0)?.changesAt == noon.addingTimeInterval(45))
        #expect(shown(after: 45)?.content.lead.step == "Needs you")
        #expect(shown(after: 3599)?.content.lead.step == "Needs you")
        #expect(shown(after: 45)?.changesAt == noon.addingTimeInterval(3600))
        #expect(shown(after: 3600) == nil)
        // when nobody saw the change, the engine's time is all there is
        #expect(activity(snapshot) == nil)
    }

    @Test func readyLeavesAfterFiveMinutes() throws {
        let snapshot = try fleetSnapshot([], done: [doneEpic(at: at)])
        #expect(try lead(snapshot, after: 299).step == "Ready")
        #expect(activity(snapshot)?.changesAt == noon.addingTimeInterval(300))
        #expect(activity(snapshot, after: 300) == nil)
        #expect(activity(try fleetSnapshot([], done: [doneEpic(at: at, ["finishedAt": NSNull()])])) == nil)
    }

    @Test func aQuotaSaysTheClockWithinADayAndTheDateBeforeIt() throws {
        let snapshot = try fleetSnapshot([stoppedEpic("usage_limit", at: at, ["resumeAt": Int((at + 30 * 3600) * 1000)])])
        #expect(try lead(snapshot).step == "Jan 16")
        #expect(try lead(snapshot).line == "No quota · Goes on tomorrow at 14:00")
        #expect(activity(snapshot)?.changesAt == noon.addingTimeInterval(6 * 3600))
        #expect(try lead(snapshot, after: 6 * 3600 + 1).step == "14:00")
        // at midnight it is no longer tomorrow
        #expect(activity(snapshot, after: 6 * 3600)?.changesAt == noon.addingTimeInterval(16 * 3600))
        #expect(try lead(snapshot, after: 16 * 3600).line == "No quota · Goes on at 14:00")
        #expect(activity(snapshot, after: 16 * 3600)?.changesAt == noon.addingTimeInterval(30 * 3600))
        // and its own time, once it has passed, is not said
        #expect(try lead(snapshot, after: 30 * 3600 - 1).step == "14:00")
        #expect(try lead(snapshot, after: 30 * 3600).step == "No quota")
        #expect(try lead(snapshot, after: 30 * 3600).line == "No quota · Goes on at the next check")
        #expect(activity(snapshot, after: 30 * 3600)?.changesAt == nil)
    }

    @Test func aPausedFleetGivesNoTimeAndAServerErrorIsNoQuota() throws {
        let fields: [String: Any] = ["resumeAt": Int((at + 3600) * 1000)]
        let paused = try lead(fleetSnapshot([stoppedEpic("usage_limit", at: at, fields)], paused: true))
        #expect((paused.step, paused.line) == ("No quota", "No quota · Goes on when Fleet is resumed"))
        let server = fields.merging(["needsHumanReason": "x", "needsHumanParams": ["cause": "serverError"]]) { $1 }
        #expect(try lead(fleetSnapshot([stoppedEpic("usage_limit", at: at, server)])).line == "Goes on at 09:00")
    }

    /// The symbol is how the states are told apart without the colour, whatever the setting of the app says.
    @Test func eachStateHasItsOwnSymbol() throws {
        let shown = try moments().dropLast().map { try lead($0) }
        var symbols: [FleetActivityContent.Tone: Set<String>] = [:]
        for epic in shown { symbols[epic.tone, default: []].insert("\(epic.narrow)") }
        #expect(symbols.count == 5)
        #expect(symbols.values.reduce(0) { $0 + $1.count } == symbols.values.reduce(into: Set<String>()) { $0.formUnion($1) }.count)
    }

    @Test func itIsBelievedForFourHoursWithNoNews() throws {
        #expect(fleetActivity(try fleetSnapshot([fleetEpic()]), now: noon)?.staleAt == noon.addingTimeInterval(4 * 3600))
    }
}
