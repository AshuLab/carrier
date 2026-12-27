import Foundation
import Testing

@testable import CarrierCore

/// Stop when finished, as the app reads it from the engine's snapshot.
struct StoppingTests {
    private func snapshot(_ file: String = "snapshot.json", stopping: Bool = true) throws -> PanelSnapshot {
        let data = try Data(contentsOf: testPaths().fixtures.appendingPathComponent(file))
        var object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["stopping"] = stopping ? true : nil
        var snapshot = try decodeSnapshot(JSONSerialization.data(withJSONObject: object))
        snapshot.paused = false
        return snapshot
    }

    private func control(_ snapshot: PanelSnapshot) -> FleetControl {
        fleetControl(.running, connection: .running(snapshot), starting: false, bundle: english.bundle, locale: english.locale)
    }

    @Test func theBlockSaysWhatItWaitsForAndOffersOnlyStopNowAndKeepRunning() throws {
        var snapshot = try snapshot()
        snapshot.problem = "GitHub is not answering"
        let shown = control(snapshot)
        #expect(shown.kind == .stopping && shown.buttons == [.stopNow, .keepRunning])
        #expect(shown.title == "Stops when they finish")
        #expect(shown.line.contains("end the step") && shown.line.contains("Takes no new work."))
        #expect(fleetRowButton(shown) == nil)
        #expect(fleetRowBadge(.attention, connection: .running(snapshot), starting: false, failure: nil, bundle: english.bundle, locale: english.locale) == "Stopping")
        let menu = ConnectionState.running(snapshot).menuStatus(bundle: english.bundle, locale: english.locale)
        #expect(menu.title == "Fleet stopping" && menu.detail?.contains("end") == true)
        #expect(ConnectionState.running(snapshot).menuLine(bundle: english.bundle, locale: english.locale).hasPrefix("Fleet stopping · "))
    }

    @Test func anEngineWithoutTheFieldIsNotStopping() throws {
        let old = try snapshot("snapshot-old-engine.json", stopping: false)
        #expect(old.isStopping == false && old.canStopWhenFinished == nil)
        #expect(control(old).buttons.contains(.stop))
    }

    @Test func nothingThatStartsWorkIsPromised() throws {
        let snapshot = try snapshot()
        let room = runningSection(snapshot, bundle: english.bundle, locale: english.locale).room
        #expect(room.line == "Nothing new starts: Fleet is stopping.")
        #expect(overviewSubtitle(snapshot, repos: 1, bundle: english.bundle, locale: english.locale).contains("check") == false)
        #expect(carrierBox(snapshot, bundle: english.bundle, locale: english.locale).rows.contains { $0.label == Copy.lifecycleBoxNextCheck(bundle: english.bundle, locale: english.locale) } == false)
        #expect(sidebarGroups(snapshot, by: .status, bundle: english.bundle, locale: english.locale).first { $0.id == "upNext" }?.title == "Waits until you start")
        let queued = try #require(snapshot.queue.first)
        let page = epicTimeline(.queued(queued, position: 1), sessions: nil, reply: nil, stopping: true, now: snapshot.now, bundle: english.bundle, locale: english.locale)
        #expect(page.first?.line == "Nothing new starts: Fleet is stopping.")
        let stopped = try #require(snapshot.epics.first { $0.status == .needsHuman })
        let card = try #require(resumeCard(stopped, canResume: true, stopping: true, bundle: english.bundle, locale: english.locale))
        #expect(card.showsButton == false && card.words.hasSuffix("Fleet is stopping: you can resume it once it starts again."))
    }

    @Test func theCurrentStepSaysItEndsAndTheNextOneWaits() throws {
        let snapshot = try snapshot()
        let epic = try #require(snapshot.epics.first { $0.status == .running })
        let steps = epicTimeline(.active(epic), sessions: nil, reply: nil, stopping: true, now: snapshot.now, bundle: english.bundle, locale: english.locale)
        #expect(steps.contains { $0.line == "Fleet is stopping: this step ends and the next one waits." })
    }

    @Test func theKeptSnapshotOfAStopThatWaitedDoesNotSayStopping() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("stopping-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        var live = try snapshot()
        live.canStopWhenFinished = true
        var keeper = SnapshotKeeper(places: CarrierPlaces(folder: folder.path))
        keeper.hear(.running(live))
        for shown in [keeper.shown(.stopped), SnapshotKeeper(places: CarrierPlaces(folder: folder.path)).shown(.stopped)] {
            #expect(shown?.snapshot.stopping == nil && shown?.snapshot.canStopWhenFinished == nil)
        }
    }

    @Test func theStopThatComesAfterTheWaitIsNotAProblem() throws {
        let source = EngineNotificationSource(bundle: english.bundle, locale: english.locale)
        _ = source.observe(.running(try snapshot()))
        #expect(source.observe(.stopped).events.isEmpty)
    }

    @Test func theQuestionCountsLiveAgentsAndAsksWithoutANumberWhenTheyAreUnknown() throws {
        var live = try snapshot(stopping: false)
        let sessions = try #require(live.sessions)
        #expect(live.stopInterrupts?.agents == sessions.count && live.runningEpics > 0)
        live.sessions = []
        #expect(live.stopInterrupts == nil && live.stopNeedsConfirmation == false)
        live.sessions = nil
        #expect(live.stopInterrupts?.agents == 0)
        let unknown = stopCarrierAlert(interrupting: 0, canWait: true, bundle: english.bundle, locale: english.locale)
        #expect(unknown.message?.hasPrefix("Agents are working.") == true)
        #expect(stopCarrierAlert(interrupting: 0, bundle: spanish.bundle, locale: spanish.locale).message?.hasPrefix("Hay agentes trabajando") == true)
    }

    @Test func aStopThatFollowsAFailedKeepRunningIsSaid() throws {
        let source = EngineNotificationSource(bundle: english.bundle, locale: english.locale)
        source.expectStop()
        _ = source.observe(.running(try snapshot()))
        source.expectRunning()
        _ = source.observe(.running(try snapshot()))
        #expect(source.observe(.stopped).events.count == 1)
        source.expectRunning()
        _ = source.observe(.running(try snapshot(stopping: false)))
        _ = source.observe(.running(try snapshot()))
        #expect(source.observe(.stopped).events.isEmpty)
    }

    @Test func aRefusedKeepRunningAndALostReplyAreBothSaid() {
        let refused = keepRunningFailedAlert(ControlError.remote(Refusal(code: "resume.shuttingDown", text: "shutting down")), bundle: english.bundle, locale: english.locale)
        #expect(refused.title == "Fleet could not keep running" && refused.message == "Carrier is already shutting down.")
        #expect(keepRunningFailedAlert(ControlError.closed, bundle: english.bundle, locale: english.locale).message == "Fleet did not answer, so it may still stop.")
    }

    @Test func theQuestionOffersWaitingFirstOnlyWhenTheEngineCan() {
        let asked = stopCarrierAlert(interrupting: 2, canWait: true, bundle: english.bundle, locale: english.locale)
        #expect(asked.buttons == ["When they finish", "Stop now", "Cancel"])
        #expect(asked.message?.contains("ends the step it is in, not the whole epic") == true)
        #expect((0...2).map { StopAnswer(button: $0, canWait: true) } == [.whenFinished, .now, .cancel])
        #expect((0...2).map { StopAnswer(button: $0, canWait: false) } == [.now, .cancel, .cancel])
    }
}
