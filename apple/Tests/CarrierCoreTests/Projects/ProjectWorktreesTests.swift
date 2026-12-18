import Foundation
import Testing
@testable import CarrierCore

// What `listProjectWorktrees` answers, which a project's row and the offer to delete it still read, and the chip of a worktree or branch.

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

@Test func eachVerdictHasItsToneAndItsWordsInBothLanguages() {
    #expect(WorktreeVerdict.allCases.map(\.tone) == [.accent, .warning, .accent, .success, .neutral, .neutral, .neutral])
    #expect(WorktreeVerdict.allCases.map { $0.words(bundle: english.bundle, locale: english.locale) } == ["In use", "Unsaved work", "In review", "Safe to remove", "PR closed", "Pushed", "Not checked"])
    #expect(WorktreeVerdict.allCases.map { $0.words(bundle: spanish.bundle, locale: spanish.locale) } == ["En uso", "Trabajo sin guardar", "En revisión", "Se puede quitar", "PR cerrado", "Subido", "Sin revisar"])
}
