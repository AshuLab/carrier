import Foundation
import Testing
@testable import CarrierCore

// The rows of a project's Worktrees and disk group (docs/specs/projects.md, Scope 13): what each says of its branch, session, age and state.

private let format = TimeFormat(style: .relative, hours: .h24, timeZone: TimeZone(identifier: "UTC")!)
private let now = Date(timeIntervalSince1970: 1_800_000_000)
private func ms(daysAgo days: Double) -> Double { (now.timeIntervalSince1970 - days * 86_400) * 1000 }

@Test func theWorktreeRowsListTheMainCloneFirstAndThenEachWorktreeWithItsActivityAndItsIntegrationInWords() {
    let pr = { (n: Int) in ProjectWorktree.PullRequest(number: n, url: "https://github.com/acme/app/pull/\(n)") }
    let reply = ProjectWorktrees(main: .init(path: "/p/app", branch: "main"), worktrees: [
        .init(path: "/w/a", branch: "carrier/a", session: .init(id: "1", title: "Add retry"), lastActiveAt: ms(daysAgo: 3), activity: .sessionOpen, integration: .prOpen, pullRequest: pr(10)),
        .init(path: "/w/b", branch: "carrier/b", session: .init(id: "2", title: "Fix sync"), lastActiveAt: ms(daysAgo: 1), integration: .merged, pullRequest: pr(11)),
        .init(path: "/w/c", branch: "carrier/c", session: .init(id: "3", title: "Spike"), lastActiveAt: ms(daysAgo: 0), activity: .uncommitted, integration: .prClosed, pullRequest: pr(12)),
        .init(path: "/w/d", branch: "carrier/d", session: .init(id: "4"), lastActiveAt: ms(daysAgo: 12), integration: .notPushed),
        .init(path: "/w/e", branch: "carrier/e", session: .init(id: "5", title: "Done"), lastActiveAt: ms(daysAgo: 2), integration: .inMain),
        .init(path: "/w/f", branch: "carrier/f", session: .init(id: "6", title: "Pushed"), lastActiveAt: ms(daysAgo: 2), integration: .pushed),
    ])
    let rows = worktreeRows(reply, now: now, format: format, bundle: english.bundle, locale: english.locale)
    #expect(rows.map(\.id) == ["/p/app", "/w/a", "/w/b", "/w/c", "/w/d", "/w/e", "/w/f"])
    #expect(rows[0] == WorktreeRow(id: "/p/app", branch: "main", kind: nil, session: nil, age: nil, activityKind: nil, integrationKind: nil, verdict: nil, facts: nil, pullRequest: nil))
    // the activity says only when there is one, and the integration is always there; the chip says one word of the two and the facts line says both
    #expect(rows.dropFirst().compactMap(\.activityKind) == [.sessionOpen, .uncommitted])
    #expect(rows.dropFirst().map(\.facts) == ["Session open · PR open", "Merged", "Uncommitted changes · PR closed", "Not pushed", "In main", "Pushed"])
    #expect(rows.dropFirst().map(\.verdict) == [.inUse, .safeToRemove, .unsavedWork, .unsavedWork, .safeToRemove, .pushed])
    #expect(rows.dropFirst().compactMap(\.integrationKind) == [.prOpen, .merged, .prClosed, .notPushed, .inMain, .pushed])
    // the pull request travels with its number and link, whatever the integration says
    #expect(rows.dropFirst().map(\.pullRequest) == [pr(10), pr(11), pr(12), nil, nil, nil])
    #expect(rows.dropFirst().map(\.age) == ["3d", "1d", "now", "12d", "2d", "2d"])
    // a session that has no title yet is still a session
    #expect(rows[4].session == "Untitled session" && rows[1].session == "Add retry")
    #expect(rows.map { $0.detail(bundle: english.bundle, locale: english.locale) } == ["Main clone", "Add retry · 3d", "Fix sync · 1d", "Spike · now", "Untitled session · 12d", "Done · 2d", "Pushed · 2d"])
}

@Test func aWorktreeWhoseSessionIsGoneSaysNoSessionAndOneWithNoBranchSaysDetached() {
    let reply = ProjectWorktrees(main: .init(path: "/p/app", branch: nil), worktrees: [
        .init(path: "/w/orphan", branch: nil, session: nil, lastActiveAt: ms(daysAgo: 40), integration: .inMain),
    ])
    let rows = worktreeRows(reply, now: now, format: format, bundle: english.bundle, locale: english.locale)
    #expect(rows[0].branch == "Detached HEAD")
    #expect(rows[1].detail(bundle: english.bundle, locale: english.locale) == "No session · 40d")
    #expect(rows[1] == WorktreeRow(id: "/w/orphan", branch: "Detached HEAD", kind: .session, session: "No session", age: "40d", activityKind: nil, integrationKind: .inMain, verdict: .safeToRemove, facts: "In main", pullRequest: nil))
}

@Test func aProjectWithNoWorktreesHasOnlyItsMainClone() {
    #expect(worktreeRows(ProjectWorktrees(main: .init(path: "/p/app", branch: "main"), worktrees: []), now: now, format: format, bundle: english.bundle, locale: english.locale).count == 1)
}

@Test func theRemoveButtonIsOnEveryWorktreeAndOffOnlyWhileItsSessionIsOpen() {
    let reply = ProjectWorktrees(main: .init(path: "/p/app", branch: "main"), worktrees: [
        .init(path: "/w/a", branch: "carrier/a", session: .init(id: "1"), lastActiveAt: ms(daysAgo: 1), activity: .sessionOpen, integration: .inMain),
        .init(path: "/w/b", branch: "carrier/b", session: .init(id: "2"), lastActiveAt: ms(daysAgo: 1), activity: .uncommitted, integration: .pushed),
        .init(path: "/w/c", branch: "carrier/c", session: nil, lastActiveAt: ms(daysAgo: 1), integration: .pushed),
    ])
    let rows = worktreeRows(reply, now: now, format: format, bundle: english.bundle, locale: english.locale)
    #expect(rows.map(\.hasRemove) == [false, true, true, true])
    // an open session turns it off with the reason; uncommitted changes are the host's refusal, said when it is pressed
    #expect(rows.map { $0.removeBlockedBy(bundle: english.bundle, locale: english.locale) } == [nil, "Its session is open", nil, nil])
}

@Test func anEpicsAReviewersAndThePersonsOwnWorktreeAreRowsWithTheirKindTheEnginesSayItRemovesThemAndNoneHasRemove() {
    let reply = ProjectWorktrees(main: .init(path: "/p/app", branch: "main"), worktrees: [
        .init(path: "/w/a", kind: .session, branch: "carrier/a", session: .init(id: "1", title: "Add retry"), lastActiveAt: ms(daysAgo: 3), integration: .pushed),
        .init(path: "/e/epic-7/app", kind: .epic, branch: nil, session: nil, lastActiveAt: ms(daysAgo: 1), integration: .inMain),
        .init(path: "/e/reviews/app/7", kind: .reviewer, branch: nil, session: nil, lastActiveAt: ms(daysAgo: 2), activity: .uncommitted, integration: .inMain),
        .init(path: "/me/app-fix", kind: .own, branch: "fix", session: nil, lastActiveAt: ms(daysAgo: 12), integration: .notPushed),
    ])
    let rows = worktreeRows(reply, sizes: ["/e/epic-7/app": 2048, "/me/app-fix": 4096], now: now, format: format, bundle: english.bundle, locale: english.locale)
    #expect(rows.map(\.kind) == [nil, .session, .epic, .reviewer, .own])
    // each row's size is the figure the page already has by folder, a dash when it has none
    #expect(rows.map(\.size) == ["—", "—", formatDiskSize(2048), "—", formatDiskSize(4096)])
    // the engine's rows say it removes them when the epic ends; the person's own says only whose it is
    #expect(rows.map { $0.detail(bundle: english.bundle, locale: english.locale) } == [
        "Main clone", "Add retry · 3d",
        "Epic worktree · 1d\nThe engine removes it when the epic ends", "Review worktree · 2d\nThe engine removes it when the epic ends", "Your worktree · 12d",
    ])
    #expect(rows.map(\.isEngines) == [false, false, true, true, false])
    // only a session's worktree has Remove; none of the others has a session to name
    #expect(rows.map(\.hasRemove) == [false, true, false, false, false])
    #expect(rows.map(\.session) == [nil, "Add retry", nil, nil, nil])
    // an epic's worktree reads as In main and still is not what Clean up would ask about
    #expect(rows[2].integrationKind == .inMain && reply.worktrees.hasFinished == false)
}

@Test func aWorktreeOfTheHostAlwaysSaysItsKindAndOneThatDoesNotIsNotRead() throws {
    let json = #"{"path":"/w/a","branch":"carrier/a","session":{"id":"1"},"lastActiveAt":1000,"activity":null,"integration":"pushed","pullRequest":null}"#
    let withKind = { (kind: String) in json.replacingOccurrences(of: "{\"path\"", with: "{\"kind\":\"\(kind)\",\"path\"") }
    let worktree = try JSONDecoder().decode(ProjectWorktree.self, from: Data(withKind("session").utf8))
    #expect(worktree.kind == .session && worktree.session == .init(id: "1") && worktree.integration == .pushed)
    #expect(try JSONDecoder().decode(ProjectWorktree.self, from: Data(withKind("epic").utf8)).kind == .epic)
    #expect(throws: DecodingError.self) { try JSONDecoder().decode(ProjectWorktree.self, from: Data(json.utf8)) }
}

@Test func cleanUpSaysHowManyWorktreesAndHowMuchBeforeAndWhatWentAndWasSkippedAfter() {
    // the size is the system's own words, in the person's locale
    let size = { (bytes: Int64) in ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }
    let one = ProjectCleanup(removed: [.init(path: "/w/a", bytes: 1_000_000_000)], skipped: [])
    #expect(cleanUpWords(one, bundle: english.bundle, locale: english.locale) == "1 worktree, \(size(1_000_000_000))")
    let two = ProjectCleanup(removed: [.init(path: "/w/a", bytes: 1_000_000_000), .init(path: "/w/b", bytes: 500_000_000)], skipped: [.init(path: "/h/worktrees/o/r/busy", reason: "Its session is open", code: "worktree.sessionOpen", params: [:])])
    #expect(cleanUpWords(two, bundle: english.bundle, locale: english.locale) == "2 worktrees, \(size(1_500_000_000))")
    // the row says what it takes in words of its own, with the count and size as the preview gives them
    let words = cleanUpWords(two, bundle: english.bundle, locale: english.locale)!
    #expect(Copy.projectsCleanUpTitle(bundle: english.bundle, locale: english.locale) == "Finished worktrees")
    #expect(Copy.projectsCleanUpDetail(words: words, bundle: english.bundle, locale: english.locale) == "Merged or already in main, nothing blocks them: 2 worktrees, \(size(1_500_000_000))")
    #expect(cleanUpReport(two, bundle: english.bundle, locale: english.locale) == "Removed 2 worktrees, \(size(1_500_000_000)). Their branches and sessions stay.\nSkipped busy: Its session is open.")
    // nothing to take hides the button; a report of nothing says so
    let none = ProjectCleanup(removed: [], skipped: [])
    #expect(cleanUpWords(none, bundle: english.bundle, locale: english.locale) == nil && cleanUpReport(none, bundle: english.bundle, locale: english.locale) == "Nothing to clean up.")
    #expect(cleanUpReport(.init(removed: [], skipped: [.init(path: "/w/x", reason: "It has uncommitted changes", code: "worktree.uncommitted", params: [:])]), bundle: english.bundle, locale: english.locale) == "Skipped x: It has uncommitted changes.")
}

@Test func thePageAsksWhatCleanUpTakesOnlyWhenAWorktreeWithASessionIsMergedOrInMain() {
    let session = ProjectWorktree.Session(id: "1")
    let worktree = { (path: String, session: ProjectWorktree.Session?, integration: ProjectWorktree.Integration) in
        ProjectWorktree(path: path, branch: nil, session: session, lastActiveAt: 0, integration: integration)
    }
    #expect([ProjectWorktree]().hasFinished == false)
    #expect([worktree("/w/a", session, .merged)].hasFinished)
    #expect([worktree("/w/a", session, .inMain)].hasFinished)
    // no session is never taken, and the other words are not finished
    #expect([worktree("/w/a", nil, .merged), worktree("/w/b", nil, .inMain)].hasFinished == false)
    #expect([.notPushed, .prOpen, .prClosed, .pushed].map { worktree("/w/a", session, $0) }.hasFinished == false)
}

@Test func onlyAWorktreeOfThePersonWhoseWorkIsNotPushedRaisesTheChip() {
    func worktrees(_ kind: ProjectWorktree.Kind, _ integration: ProjectWorktree.Integration) -> [ProjectWorktree] {
        [.init(path: "/w/a", kind: kind, branch: "carrier/a", session: nil, lastActiveAt: 0, integration: integration)]
    }
    let states: [ProjectWorktree.Integration] = [.merged, .inMain, .notPushed, .prOpen, .prClosed, .pushed]
    // a session's and one the person made: only the one whose work is not pushed asks for them
    for kind in [ProjectWorktree.Kind.session, .own] {
        #expect(states.filter { worktrees(kind, $0).hasUnpushedWork } == [.notPushed], Comment(rawValue: "\(kind)"))
    }
    // the engine's own are its to remove when the epic ends
    for kind in [ProjectWorktree.Kind.epic, .reviewer] { #expect(states.contains { worktrees(kind, $0).hasUnpushedWork } == false, Comment(rawValue: "\(kind)")) }
    // one among several is enough, and none at all asks for nothing
    #expect((worktrees(.session, .pushed) + worktrees(.session, .notPushed)).hasUnpushedWork)
    #expect([ProjectWorktree]().hasUnpushedWork == false)
}

@Test func theVerdictIsTheOneWordOfTheActivityAndTheIntegrationInTheOrderThatPutsWhatWouldBeLostFirst() {
    // a session open is what is going on, whatever else is true of the worktree
    #expect(WorktreeVerdict(activity: .sessionOpen, integration: .notPushed) == .inUse)
    #expect(WorktreeVerdict(activity: .sessionOpen, integration: .merged) == .inUse)
    // then what would be lost: changes that are not committed, commits no remote holds, even when a pull request is open
    #expect(WorktreeVerdict(activity: .uncommitted, integration: .inMain) == .unsavedWork)
    #expect(WorktreeVerdict(activity: .uncommitted, integration: .prOpen) == .unsavedWork)
    #expect(WorktreeVerdict(activity: nil, integration: .notPushed) == .unsavedWork)
    // then where the work went
    #expect(WorktreeVerdict(activity: nil, integration: .prOpen) == .inReview)
    #expect(WorktreeVerdict(activity: nil, integration: .merged) == .safeToRemove)
    #expect(WorktreeVerdict(activity: nil, integration: .inMain) == .safeToRemove)
    #expect(WorktreeVerdict(activity: nil, integration: .prClosed) == .prClosed)
    #expect(WorktreeVerdict(activity: nil, integration: .pushed) == .pushed)
}

@Test func eachVerdictHasItsToneAndItsWordsInBothLanguages() {
    #expect(WorktreeVerdict.allCases.map(\.tone) == [.accent, .warning, .accent, .success, .neutral, .neutral])
    #expect(WorktreeVerdict.allCases.map { $0.words(bundle: english.bundle, locale: english.locale) } == ["In use", "Unsaved work", "In review", "Safe to remove", "Pushed", "PR closed"])
    #expect(WorktreeVerdict.allCases.map { $0.words(bundle: spanish.bundle, locale: spanish.locale) } == ["En uso", "Trabajo sin guardar", "En revisión", "Se puede quitar", "Subido", "PR cerrado"])
}
