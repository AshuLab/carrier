import Foundation
import Testing
@testable import CarrierCore

private let note = "Fleet reads it when it starts"
private let folder = "/Users/ana/.carrier/projects/a/b"
private func snapshot(_ watched: [(String, Bool)]) throws -> PanelSnapshot {
    let url = testPaths().fixtures.appendingPathComponent("snapshot.json")
    var snapshot = try decodeSnapshot(Data(contentsOf: url))
    let agents = try #require(snapshot.watched?.first).agents
    snapshot.watched = watched.map { PanelSnapshot.Watched(repo: $0.0, lastCheckedAt: snapshot.now - 120_000, ok: $0.1, error: $0.1 ? nil : "GitHub refused it", agents: agents) }
    return snapshot
}

@Test func aRepoTheEngineKnowsShowsItsEpicsAndItsLastCheck() throws {
    var live = try snapshot([("a/b", true)])
    live.epics = []
    live.queue = []
    let row = repoRows(draft: ["a/b"], saved: ["a/b"], snapshot: live, bundle: english.bundle, locale: english.locale)[0]
    let status = repoStatus(row, projectFolder: folder, cloneExists: true, notLoaded: note, bundle: english.bundle, locale: english.locale)
    #expect(status.epics == "None ready · none running" && status.lastCheck == "Checked 2m ago" && status.note == nil)
    #expect(status.clonePath == folder)
    #expect(status.canRevealClone && status.gitHubURL?.absoluteString == "https://github.com/a/b")
}

@Test func theEpicsReadyRunningAndWaitingAreSaid() {
    let row = RepoRow(name: "a/b", health: .ok, line: "Checked 2m ago", epics: RepoEpics(running: 1, queued: 3, needsYou: 2), isNew: false, isLoaded: true)
    #expect(repoStatus(row, projectFolder: folder, cloneExists: true, notLoaded: note, bundle: english.bundle, locale: english.locale).epics == "3 ready · 1 running · 2 wait for you")
}

@Test func whileCarrierIsStoppedEveryRepoSaysCarrierReadsItWhenItStarts() {
    let row = repoRows(draft: ["a/b"], saved: ["a/b"], snapshot: nil, bundle: english.bundle, locale: english.locale)[0]
    let status = repoStatus(row, projectFolder: folder, cloneExists: true, notLoaded: note, bundle: english.bundle, locale: english.locale)
    #expect(status.epics == nil && status.lastCheck == nil && status.note == note)
}

