import Foundation
import Testing
@testable import CarrierCore

// What a row of the project's worktrees and branches says, and the question before something goes (docs/macos/projects.md): each answer removes exactly what it names.

private let b = english.bundle
private let l = english.locale

private func ref(
    _ id: String = "b:x", _ place: ProjectRef.Place = .branch, branch: String? = "x", path: String? = nil, origin: String? = nil, isDefault: Bool = false, session: ProjectRef.Session? = nil,
    sessionBranch: Bool = false, open: Bool = false, locked: Bool = false, check: ProjectRef.Check? = .init(verdict: .safe)
) -> ProjectRef {
    ProjectRef(id: id, place: place, path: path, branch: branch, sha: "abc", origin: origin, isDefault: isDefault, session: session, sessionBranch: sessionBranch, open: open, locked: locked, check: check)
}

private func ask(_ ref: ProjectRef) -> RefQuestion { refQuestion(ref, defaultBranch: "main", bundle: b, locale: l) }

@Test func aVerdictTheAppHasNoNameForReadsAsNotCheckedNeverAsSafe() throws {
    let json = #"{"id":"b:x","where":"branch","category":"other","branch":"x","sha":"abc","isDefault":false,"open":false,"locked":false,"at":0,"verdict":"brandNew"}"#
    #expect(try JSONDecoder().decode(ProjectRef.self, from: Data(json.utf8)).check?.verdict == .unchecked)
}

@Test func aRowHasTheSameLinesBeforeItsCheckAsAfter() {
    let lines = { (check: ProjectRef.Check?) in ref(check: check).lines(now: Date(), bundle: b, locale: l) }
    #expect(lines(nil) == [" ", " "] && lines(.init(verdict: .safe)) == [" ", "In main"])
}

@Test func nothingOfARunningEpicCanBeRemovedAndSeveralAtOnceLeaveOutWhatIsRemovedWithCare() {
    #expect(ref(locked: true).canRemove == false && ref(locked: true).canPick == false)
    #expect(ref().canPick && ref("w:/a", .worktree, path: "/a").canPick)
    let alone = [ref(open: true), ref(isDefault: true), ref(origin: "abc"), ref("o:x", .origin)]
    #expect(alone.map(\.canPick) == [false, false, true, false])
    #expect(ref("main", .main, isDefault: true).canRemove == false && ref("main", .main, branch: "release").canRemove)
}

@Test func aBranchOnOriginIsOnlyDeletedThereByTheAnswerThatSaysSo() {
    let question = ask(ref(origin: "def", check: .init(verdict: .pushed)))
    #expect(question.answers.map(\.title) == ["Delete local branch", "Delete local and on origin"])
    #expect(question.answers.map { $0.removals[0].origin } == [nil, "def"])
}

@Test func theQuestionOfAWorktreeNamesWhatIsLostAndKeepsTheBranchUnlessTheAnswerTakesIt() {
    let dirty = ref("w:/a", .worktree, path: "/a", check: .init(verdict: .unsaved, dirty: 3, env: [".env"]))
    let question = ask(dirty)
    #expect(question.message.contains("3 uncommitted files are lost.") && question.message.contains(".env"))
    #expect(question.answers.map(\.title) == ["Remove folder anyway", "Remove folder and delete branch anyway"])
    #expect(question.answers.map { $0.removals[0].branch } == [nil, true])
    // the host removes only what the person was told of
    #expect(question.answers[0].removals[0].dirty == 3 && question.answers[0].removals[0].sha == "abc" && question.answers[0].removals[0].stop == nil)
    #expect(ask(ref("w:/a", .worktree, path: "/a", session: .init(id: "1"), open: true, check: .init(verdict: .inUse))).answers[0].removals[0].stop == true)
}

@Test func severalWithWorkToLoseOfferTheRestFirstAndNeverTouchOrigin() {
    let sound = ref("b:done", origin: "def")
    let losing = ref("b:wip", branch: "wip", check: .init(verdict: .unsaved, onlyHere: 2))
    let unread = ref("w:/u", .worktree, path: "/u", check: .init(verdict: .unchecked, unread: true))
    let question = refsQuestion([sound, losing, unread], size: 0, defaultBranch: "main", bundle: b, locale: l)
    #expect(question.answers.map { $0.removals.map(\.id) } == [["b:done"], ["b:done", "b:wip"]])
    #expect(question.answers.flatMap(\.removals).allSatisfy { $0.origin == nil && $0.branch == nil })
}

@Test func cleanUpAsksOnlyForWhatIsStillSafeAndKeepsASessionsBranch() {
    let tree = ref("w:/a", .worktree, path: "/a"), sessions = ref("w:/s", .worktree, path: "/s", session: .init(id: "1"))
    let removals = cleanUpQuestion([tree, sessions, ref()], defaultBranch: "main", bundle: b, locale: l).answers[0].removals
    #expect(removals.map(\.branch) == [true, nil, nil] && removals.allSatisfy { $0.safeOnly == true && $0.origin == nil })
    #expect(finishedWords([tree, ref()], size: 0, bundle: b, locale: l) == "1 worktree and 1 branch")
}
