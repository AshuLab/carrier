import Foundation
import Testing
@testable import CarrierCore

// The rows of a project's Worktrees and disk group (docs/specs/projects.md, Scope 13): what each says of its branch, session, age and state.

private let format = TimeFormat(style: .relative, hours: .h24, timeZone: TimeZone(identifier: "UTC")!)
private let now = Date(timeIntervalSince1970: 1_800_000_000)
private func ms(daysAgo days: Double) -> Double { (now.timeIntervalSince1970 - days * 86_400) * 1000 }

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
        "Epic worktree · 1d\nFleet removes it when the epic ends", "Review worktree · 2d\nFleet removes it when the epic ends", "Your worktree · 12d",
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
