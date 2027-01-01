import Foundation
import Testing

@testable import CarrierCore

// The snapshot kept in the Carrier folder: saved while the engine answers, read by the next app, never taken from elsewhere.

private final class Home {
    let folder = NSTemporaryDirectory() + "kept-\(UUID().uuidString)"
    var places: CarrierPlaces { CarrierPlaces(folder: folder) }
    deinit { try? FileManager.default.removeItem(atPath: folder) }
}

private func fixture(_ name: String) throws -> PanelSnapshot {
    try decodeSnapshot(Data(contentsOf: testPaths().fixtures.appendingPathComponent(name)))
}

private func heard(_ home: Home, _ snapshot: PanelSnapshot) -> SnapshotKeeper {
    var keeper = SnapshotKeeper(places: home.places)
    keeper.hear(.running(snapshot))
    return keeper
}

@Test(arguments: ["snapshot.json", "snapshot-old-engine.json"]) func theNextAppReadsWhatTheEngineSaidLast(name: String) throws {
    let home = Home()
    let snapshot = try fixture(name)
    _ = heard(home, snapshot)
    let read = try #require(SnapshotKeeper(places: home.places).kept)
    #expect(read.epics.map(\.issue) == snapshot.epics.map(\.issue) && read.done == snapshot.done && read.queue == snapshot.queue && read.now == snapshot.now)
    let mode = try FileManager.default.attributesOfItem(atPath: home.places.fleetSnapshot)[.posixPermissions] as? Int
    #expect(mode == 0o600)
}

@Test func anotherFolderANewerFormatOrAFileThatDoesNotDecodeShowNothing() throws {
    let home = Home(), other = Home()
    _ = heard(home, try fixture("snapshot.json"))
    try FileManager.default.createDirectory(atPath: other.places.appState, withIntermediateDirectories: true)
    try FileManager.default.copyItem(atPath: home.places.fleetSnapshot, toPath: other.places.fleetSnapshot)
    #expect(SnapshotKeeper(places: other.places).kept == nil)
    let file = URL(fileURLWithPath: home.places.fleetSnapshot)
    let newer = try String(contentsOf: file, encoding: .utf8).replacingOccurrences(of: "\"schemaVersion\" : 1", with: "\"schemaVersion\" : 2")
    try Data(newer.utf8).write(to: file)
    #expect(SnapshotKeeper(places: home.places).kept == nil)
    try Data("{".utf8).write(to: file)
    #expect(SnapshotKeeper(places: home.places).kept == nil)
}

@Test func aClockThatOnlyMovedIsWrittenOnceAMinuteAndAChangeAtOnce() throws {
    let home = Home()
    var snapshot = try fixture("snapshot.json")
    var keeper = heard(home, snapshot)
    let first = snapshot.now
    func saved() -> PanelSnapshot? { SnapshotKeeper(places: home.places).kept }
    snapshot.now += 3000
    keeper.hear(.running(snapshot))
    #expect(saved()?.now == first && keeper.kept?.now == snapshot.now)
    snapshot.paused.toggle()
    keeper.hear(.running(snapshot))
    #expect(saved()?.paused == snapshot.paused)
    snapshot.now += 60_000
    keeper.hear(.running(snapshot))
    #expect(saved()?.now == snapshot.now)
}

@Test func aLiveSnapshotWinsAndAStoppedEngineShowsTheKeptOneWithoutWhatOnlyARunningOneKnows() throws {
    let home = Home()
    var kept = try fixture("snapshot.json")
    (kept.problem, kept.nextCheckAt) = ("GitHub is not answering", kept.now + 1000)
    var keeper = heard(home, kept)
    keeper.hear(.stopped)
    var live = kept
    live.epics = []
    #expect(keeper.shown(.running(live)) == ShownSnapshot(snapshot: live, off: false))
    let shown = try #require(keeper.shown(.stopped))
    #expect(shown.off && shown.snapshot.epics == kept.epics && shown.snapshot.problem == nil && shown.snapshot.nextCheckAt == nil && shown.snapshot.sessions == nil)
    // not heard from yet: a launch over a running engine must not say it is stopped
    #expect(keeper.shown(nil) == nil)
    #expect(keeper.shown(.incompatible(update: nil)) == nil)
    #expect(SnapshotKeeper(places: Home().places).shown(.stopped) == nil)
}

@Test func theSavedFileHoldsNoAgentText() throws {
    let home = Home()
    var snapshot = try fixture("snapshot.json")
    let index = try #require(snapshot.epics.firstIndex { $0.status == .running })
    (snapshot.epics[index].lastError, snapshot.epics[index].blockerTitles, snapshot.problem) = ("token-in-error", ["token-in-blocker"], "token-in-problem")
    var sessions = try #require(snapshot.sessions)
    sessions[0].last = .init(kind: "text", text: "token-in-session", at: snapshot.now)
    snapshot.sessions = sessions
    var keeper = heard(home, snapshot)
    let saved = try String(contentsOfFile: home.places.fleetSnapshot, encoding: .utf8)
    #expect(saved.contains("token-in") == false)
    // what only moved with the agent's work writes nothing
    snapshot.now += 3000
    snapshot.epics[index].lastActivityAt = snapshot.now
    snapshot.sessions?[0].last?.text = "another line"
    keeper.hear(.running(snapshot))
    #expect(try String(contentsOfFile: home.places.fleetSnapshot, encoding: .utf8) == saved)
}

@Test func whatAnAgentWroteAboutAStopIsNotWrittenToDisk() throws {
    let home = Home()
    var snapshot = try fixture("snapshot.json")
    snapshot.epics[0].needsHumanOptions = [.init(title: "a", detail: "secret")]
    snapshot.epics[0].positions = .init(reviewer: .init(slot: "reviewer", name: nil, blockers: ["secret"]), author: nil, more: nil)
    (snapshot.epics[0].needsHumanReason, snapshot.epics[0].needsHumanCode, snapshot.epics[0].needsHumanParams) = ("secret-reason", "epic.stop.agentNeedsHuman", ["reason": .string("secret-reason")])
    _ = heard(home, snapshot)
    let read = try #require(SnapshotKeeper(places: home.places).kept)
    #expect(read.epics[0].needsHumanOptions == nil && read.epics[0].positions == nil)
    #expect(try String(contentsOfFile: home.places.fleetSnapshot, encoding: .utf8).contains("secret") == false)
}

@Test func whyAnEpicStoppedIsKeptWhenTheEngineSaidItAndItsCauseAlways() throws {
    let home = Home()
    var snapshot = try fixture("snapshot.json")
    func stop(_ index: Int, _ kind: String, _ code: String, _ params: [String: TextParam]) {
        (snapshot.epics[index].status, snapshot.epics[index].needsHumanKind, snapshot.epics[index].needsHumanReason) = (.needsHuman, kind, "why")
        (snapshot.epics[index].needsHumanCode, snapshot.epics[index].needsHumanParams) = (code, params)
    }
    stop(0, "timeout", "epic.stop.timeout", ["stage": "ship", "limit": "4 h"])
    stop(1, "usage_limit", "epic.stop.usageLimitWakeRefused", ["cause": "serverError", "why": "secret"])
    stop(2, "auth", "epic.stop.auth", ["profile": "p", "detail": "secret"])
    let live = snapshot
    _ = heard(home, snapshot)
    let read = try #require(SnapshotKeeper(places: home.places).kept)
    #expect(read.epics[0].needsHumanReason == "why" && read.epics[0].needsHumanParams == live.epics[0].needsHumanParams)
    #expect(interventionLine(read.epics[1], bundle: english.bundle, locale: english.locale) != "no quota")
    #expect(errorWords(read.epics[2], bundle: english.bundle, locale: english.locale) == errorWords(live.epics[2], bundle: english.bundle, locale: english.locale))
    #expect(try String(contentsOfFile: home.places.fleetSnapshot, encoding: .utf8).contains("secret") == false)
}
