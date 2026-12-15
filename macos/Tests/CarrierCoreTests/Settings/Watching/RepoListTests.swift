import Foundation
import Testing
@testable import CarrierCore

private let fixtures = testPaths().fixtures

private func running() throws -> PanelSnapshot {
    try decodeSnapshot(Data(contentsOf: fixtures.appendingPathComponent("snapshot.json")))
}

private let file = #"""
{"keep":"~/work","pollIntervalMinutes":2,"limits":{"maxReviews":7},"profiles":{"a":{"kind":"gh"}},
 "repos":[{"name":"AshuLab/carrier"},{"name":"acme/web","agents":{"author":{"profile":"other-bot"}}},{"name":"vemec/encaja"}]}
"""#

@Test(arguments: ["", "acme", "acme/", "/web", "a/b/c", "../web", "acme/..", "./x", "a b/c", "a/b c", "é/x", "a/b\n"])
func anythingElseIsNot(name: String) { #expect(isRepoName(name) == false) }

@Test func theRowsSayHowEachRepoIs() throws {
    var snapshot = try running()
    let name = try #require(snapshot.watched?.first?.repo)
    snapshot.watched = [PanelSnapshot.Watched(repo: name, lastCheckedAt: snapshot.now - 120_000, ok: true, error: nil, agents: snapshot.watched!.first!.agents),
                        PanelSnapshot.Watched(repo: "bad/repo", lastCheckedAt: snapshot.now, ok: false, error: "GitHub refused the profile", agents: snapshot.watched!.first!.agents)]
    let rows = repoRows(draft: [name, "bad/repo", "later/one", "new/repo"], saved: [name, "bad/repo", "later/one"], snapshot: snapshot, bundle: english.bundle, locale: english.locale)
    #expect(rows[0].health == .ok && rows[0].line.hasPrefix("Checked 2m"))
    #expect(rows[1].health == .error && rows[1].line == "GitHub refused the profile")
    #expect(rows[2].health == .unknown && rows[2].line == "Fleet has not picked it up yet")
    #expect(rows[3].isNew && rows[3].line.hasPrefix("Not checked yet"))

    let stopped = repoRows(draft: ["a/b"], saved: ["a/b"], snapshot: nil, bundle: english.bundle, locale: english.locale)
    #expect(stopped == [RepoRow(name: "a/b", health: .unknown, line: "Fleet is stopped", epics: nil, isNew: false)])
    #expect(stopped[0].owner == "a" && stopped[0].repo == "b" && stopped[0].gitHubURL?.absoluteString == "https://github.com/a/b")
    #expect(tildePath("/Users/ana/.carrier/engine/repos/a/b", home: "/Users/ana") == "~/.carrier/engine/repos/a/b" && tildePath("/srv/x", home: "/Users/ana") == "/srv/x")
}

// MARK: the Carrier switch of a project (docs/specs/projects.md, "The watch")

@Test func aHostWithNoEngineConfigSaysCarrierIsNotSetUpThereAndIsNotAProblem() {
    let row = projectWatchRow(repo: "acme/web", repos: nil, configMissing: true, engineRunning: false, outcome: nil, failure: nil, bundle: english.bundle, locale: english.locale)
    #expect(row.isOn == false && row.canChange == false && row.problem == nil && row.detail == "Fleet is not set up on this server yet. Run carrier init on it.")
    // not being able to say is the orange problem, as before
    let unknown = projectWatchRow(repo: "acme/web", repos: nil, engineRunning: false, outcome: nil, failure: nil, bundle: english.bundle, locale: english.locale)
    #expect(unknown.problem != nil)
}

@Test func withTheHostsEngineStoppedTheRowSaysItIsStoppedAndReadsTheListWhenItStarts() {
    let on = projectWatchRow(repo: "acme/web", repos: ["acme/web"], engineRunning: false, outcome: .nobody, failure: nil, bundle: english.bundle, locale: english.locale)
    #expect(on.detail == "Fleet is stopped. It reads acme/web when it starts." && on.problem == nil)
    let off = projectWatchRow(repo: "acme/web", repos: [], engineRunning: false, outcome: nil, failure: nil, bundle: english.bundle, locale: english.locale)
    #expect(off.detail == "Fleet does not look for epics marked ready in acme/web. Fleet reads the list when it starts.")
}

@Test func aRefusedChangeOrAnEngineThatKeptItsSettingsIsAnOrangeProblemOnTheRow() {
    let refused = projectWatchRow(repo: "a/web", repos: ["a/web"], engineRunning: true, outcome: .refused(.words("repos.0.name: bad")), failure: nil, bundle: english.bundle, locale: english.locale)
    #expect(refused.problem == "Saved, but Fleet kept its settings: repos.0.name: bad" && refused.detail == "Not in use: Fleet kept its previous settings")
    let silent = projectWatchRow(repo: "a/web", repos: ["a/web"], engineRunning: true, outcome: .noAnswer, failure: nil, bundle: english.bundle, locale: english.locale)
    #expect(silent.problem?.isEmpty == false && silent.detail.hasPrefix("Fleet did not answer"))
    let failed = projectWatchRow(repo: "a/web", repos: [], engineRunning: true, outcome: nil, failure: "other/web has the same folder name as a/web, and Fleet cannot tell them apart", bundle: english.bundle, locale: english.locale)
    #expect(failed.problem?.hasPrefix("other/web has the same folder name") == true)
    let invalid = projectWatchRow(repo: "c/web", repos: ["a/web", "b/web"], engineRunning: true, outcome: nil, failure: nil, bundle: english.bundle, locale: english.locale)
    #expect(invalid.problem == "b/web has the same folder name as a/web, and Fleet cannot tell them apart")
    // a host that could not say what it watches (older than the app): the row cannot be changed and says so
    let unreadable = projectWatchRow(repo: "a/web", repos: nil, engineRunning: false, outcome: nil, failure: nil, bundle: english.bundle, locale: english.locale)
    #expect(unreadable.canChange == false && unreadable.problem?.hasPrefix("This server could not say what Fleet watches") == true)
}
