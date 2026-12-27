import Foundation
import Testing

@testable import CarrierCore

// Fleet's block of controls over `FleetState` and the connection: what it says and which buttons it has in every state, the steps of a start and what was left halfway.

private func fixture(_ name: String = "snapshot.json") throws -> PanelSnapshot {
    var snapshot = try decodeSnapshot(Data(contentsOf: testPaths().fixtures.appendingPathComponent(name)))
    snapshot.stopping = nil  // the golden one is stopping
    return snapshot
}

private func snapshot(busy: Int, total: Int = 3, paused: Bool = false, problem: String? = nil) throws -> ConnectionState {
    var snapshot = try fixture()
    (snapshot.slots.busy, snapshot.slots.total, snapshot.paused, snapshot.problem, snapshot.nextCheckAt) = (busy, total, paused, problem, snapshot.now + 180_000)
    return .running(snapshot)
}

private func control(
    _ fleet: FleetState, _ connection: ConnectionState?, starting: Bool = false, failure: String? = nil, kept: PanelSnapshot? = nil, missing: String? = nil
) -> FleetControl {
    fleetControl(fleet, connection: connection, starting: starting, failure: failure, kept: kept, missing: missing, bundle: english.bundle, locale: english.locale)
}

@Test func theBlockOfARunningFleetSaysHowBusyItIsAndOffersCheckPauseAndStop() throws {
    let running = control(.running, try snapshot(busy: 2))
    #expect(running.kind == .running && running.title == "Running" && running.line == "2 working and room for 1 more. Next check in 3m.")
    #expect(running.buttons == [.checkNow, .pause, .stop])
    let idle = control(.running, try snapshot(busy: 0))
    #expect(idle.kind == .idle && idle.title == "Idle" && idle.line.hasPrefix("Nothing running, room for 3.") && idle.buttons == [.checkNow, .pause, .stop])
    #expect(control(.running, try snapshot(busy: 3)).line.hasPrefix("3 working, no room left."))
}

@Test func aPausedFleetOffersResumeAndAProblemShowsItsWords() throws {
    let paused = control(.running, try snapshot(busy: 2, paused: true))
    #expect(paused.kind == .paused && paused.line == "Takes no new work. The 2 running go on until they end." && paused.buttons == [.stop, .resume])
    #expect(control(.running, try snapshot(busy: 0, paused: true)).line == "Takes no new work.")
    let problem = control(.attention, try snapshot(busy: 1, problem: "GitHub is not answering"))
    #expect(problem.kind == .problem && problem.line == "GitHub is not answering" && problem.buttons == [.checkNow, .pause, .stop])
    #expect(control(.attention, .incompatible(update: "Update Carrier")).buttons == [] && control(.attention, .incompatible(update: "Update Carrier")).line == "Update Carrier")
}

@Test func aStartingFleetCanBeCancelledAndAFailedOneRetried() {
    let starting = control(.stoppedReady, .stopped, starting: true)
    #expect(starting.kind == .starting && starting.title == "Starting" && starting.buttons == [.cancel])
    let failed = control(.stoppedReady, .stopped, failure: "It exited.")
    #expect(failed.kind == .failed && failed.line == "It exited. Nothing was lost." && failed.buttons == [.retry] && failed.canStart)
    let missing = control(.stoppedMissing([.repos]), .stopped, failure: "It exited.", missing: "Choose a repository.")
    #expect(missing.canStart == false && missing.line == "Choose a repository." && missing.buttons == [.settings, .retry])
    #expect(control(.stoppedReady, nil).buttons == [])
}

@Test func aStoppedFleetSaysWhatStartingWillDoAndOffersNothingThatNeedsTheEngine() throws {
    var kept = try fixture()
    let running = kept.epics.filter { $0.status == .running }.count
    kept.repos = 4
    let stopped = control(.stoppedReady, .stopped, kept: kept)
    #expect(running > 0 && stopped.kind == .stopped && stopped.buttons == [.start] && stopped.canStart)
    #expect(stopped.line.hasPrefix("When it starts, \(running) piece") && stopped.line.hasSuffix("looks for more in 4 repositories."))
    kept.epics = []
    #expect(control(.stoppedReady, .stopped, kept: kept).line == "When it starts, it looks for work in 4 repositories.")
    let missing = control(.stoppedMissing([.repos]), .stopped, kept: kept, missing: "Choose a repository.")
    #expect(missing.line == "Choose a repository." && missing.buttons == [.settings, .start] && missing.canStart == false)
}

@Test func theStepsOfAStartMarkTheOneThatFailedWithWhy() throws {
    let kept = try fixture()
    func steps(_ failure: LaunchFailure?) -> [StartStep] { fleetStartSteps(failure, kept: kept, bundle: english.bundle, locale: english.locale) }
    #expect(steps(nil).map(\.state) == [.done, .current, .waiting, .waiting])
    let exited = steps(LaunchFailure(reason: "It exited.", tail: "one\ncarrier: gh said no"))
    #expect(exited.map(\.state) == [.done, .error, .waiting, .waiting] && exited[1].detail == "carrier: gh said no · Fix what it says and press Retry.")
    let refused = steps(LaunchFailure(reason: "Node is too old.", tail: ""))
    #expect(refused.map(\.state) == [.error, .waiting, .waiting, .waiting] && refused[0].detail == "Node is too old. · Fix what it says and press Retry.")
    var idle = kept
    idle.epics = []
    #expect(fleetStartSteps(nil, kept: idle).count == 3)
}

@Test func onlyTheEpicsThatWereRunningAreLeftHalfway() throws {
    let kept = try fixture()
    let rows = leftHalfway(kept, bundle: english.bundle, locale: english.locale)
    #expect(rows.map(\.selection) == kept.epics.filter { $0.status == .running || $0.isWaiting }.map { Selection.epic(repo: $0.repo, issue: $0.issue) })
    #expect(rows.isEmpty == false && rows.allSatisfy { $0.line.hasPrefix("Stopped at: ") })
}

@Test func aRunningEngineKeepsItsControlsWhateverItsFileSays() throws {
    for fleet: FleetState in [.notSet, .invalid] {
        let shown = control(fleet, try snapshot(busy: 1))
        #expect(shown.kind == .running && shown.title == "Running" && shown.buttons == [.checkNow, .pause, .stop])
    }
}

@Test func theSidebarBadgeSaysAStartUnderWayAndAFailedOne() {
    func badge(starting: Bool, failure: String?) -> String {
        fleetRowBadge(.stoppedReady, connection: .stopped, starting: starting, failure: failure, bundle: english.bundle, locale: english.locale)
    }
    #expect(badge(starting: true, failure: nil) == "Starting")
    #expect(badge(starting: false, failure: "It exited.") == "Could not start")
    #expect(badge(starting: false, failure: nil) == "Stopped")
}

@Test func theSidebarsPlayOrPauseIsTheBlocksOwnAndThereOnlyWhenItOffersIt() throws {
    #expect(fleetRowButton(control(.running, try snapshot(busy: 1))) == .pause)
    #expect(fleetRowButton(control(.running, try snapshot(busy: 1, paused: true))) == .resume)
    #expect(fleetRowButton(control(.stoppedReady, .stopped)) == .start)
    #expect(fleetRowButton(control(.stoppedReady, .stopped, failure: "It exited.")) == .retry)
    #expect(fleetRowButton(control(.stoppedReady, .stopped, starting: true)) == nil)
    #expect(fleetRowButton(control(.stoppedMissing([.repos]), .stopped)) == nil)
    #expect(fleetRowButton(control(.stoppedReady, nil)) == nil)
}

@Test func theLogUnderTheStepsIsOnlyThereWhenItSaysMoreThanTheFailedStep() {
    #expect(fleetStartLog(nil) == nil)
    #expect(fleetStartLog(LaunchFailure(reason: "It exited.", tail: "carrier: gh said no\n")) == nil)
    #expect(fleetStartLog(LaunchFailure(reason: "It exited.", tail: "one\ncarrier: gh said no")) == "one\ncarrier: gh said no")
}

@Test func aStoppedFleetSubtitleCountsTheRepositoriesOfItsFile() {
    let file = settings(#"{"repos":[{"name":"acme/web"},{"name":"acme/api"}],"profiles":{},"agents":{}}"#)
    #expect(fleetOffSubtitle(.set(file), bundle: english.bundle, locale: english.locale) == "2 repos")
    #expect(fleetOffSubtitle(.unknown, bundle: english.bundle, locale: english.locale) == "")
}

@Test func whatWasRunningReadsAsStoppedInTheSidebarAndHasNoAge() throws {
    var kept = try fixture()
    kept.now += 3_600_000
    let groups = sidebarGroups(kept, by: .status, off: true, bundle: english.bundle, locale: english.locale)
    let halted = try #require(groups.first { $0.title == "Left halfway" })
    #expect(halted.rows.isEmpty == false && groups.contains { $0.title == "Working" } == false)
    for row in halted.rows {
        #expect(row.halfway && row.age.isEmpty && row.detail.hasPrefix("Stopped at: "))
        let spoken = row.spoken(bundle: english.bundle, locale: english.locale)
        #expect(spoken.contains("Stopped") && spoken.contains("Running") == false)
        #expect(row.card.facts.contains { $0.label == "In this step" } == false && row.card.timeline == nil && row.card.steps.contains { $0.state == .current } == false)
    }
    let live = try #require(sidebarGroups(kept, by: .status, bundle: english.bundle, locale: english.locale).first { $0.title == "Working" })
    #expect(live.rows.allSatisfy { $0.halfway == false && $0.age.isEmpty == false && $0.card.facts.contains { $0.label == "In this step" } })
}

@Test func theDetailsOfAnEpicLeftHalfwayHaveNoStepTime() throws {
    let kept = try fixture()
    let epic = try #require(kept.epics.first { $0.status == .running })
    func rows(off: Bool) -> [DetailsRow] {
        detailsTab(.active(epic), reply: nil, off: off, now: kept.now + 3_600_000, bundle: english.bundle, locale: english.locale).groups.flatMap(\.rows)
    }
    let halted = rows(off: true)
    #expect(halted.first { $0.field == .stage }?.value == DetailsRow.dash && halted.first { $0.field == .totalTime }?.value == DetailsRow.dash)
    #expect(halted.contains { $0.field == .lastActivity } == false && rows(off: false).contains { $0.field == .lastActivity })
}
