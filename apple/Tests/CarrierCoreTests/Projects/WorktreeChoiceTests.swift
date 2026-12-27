import Foundation
import Testing
@testable import CarrierCore

// The worktree half of the new-session sentence as pure values over the `workspace` reply: golden replies of the fixture host
// (`Tests/Fixtures/chat-workspace.json`, `chat-fetch.json`, `chat-names.json`), decoded as the app decodes the host's answer.

private let fixtures = testPaths().fixtures

private func golden(_ file: String) throws -> [String: Any] {
    try #require(JSONSerialization.jsonObject(with: Data(contentsOf: fixtures.appendingPathComponent(file))) as? [String: Any])
}

private func workspace(_ folder: String, in file: String = "chat-workspace.json") throws -> WorkspaceInfo {
    let reply = try #require(golden(file)[folder])
    return try JSONDecoder().decode(WorkspaceInfo.self, from: JSONSerialization.data(withJSONObject: reply))
}

private let carrier = "/Users/dev/carrier"  // git, on main, 3 uncommitted files, fetched
private let web = "/Users/dev/web"  // git, clean, detached HEAD, never fetched
private let notes = "/Users/dev/notes"  // not a git repository
private let bare = "/Users/dev/bare.git"

@Test func theStartingBranchIsTheDefaultOneThenTheCheckedOutOneThenNilToAsk() throws {
    #expect(defaultStartBranch(try workspace(carrier)) == "main")
    #expect(defaultStartBranch(try workspace("/Users/dev/work/web")) == "develop")
    // another branch checked out: still the default one, on the side the setting says
    let elsewhere = WorkspaceInfo(folder: "/w", branch: "docs/x", defaultBranch: "main", branches: [.init(name: "main", remote: false), .init(name: "docs/x", remote: false), .init(name: "origin/main", remote: true)])
    #expect(startPoint(picked: nil, in: elsewhere, choice: nil, setting: .remote)?.ref == "origin/main")
    // detached: the repository's default branch, as the host lists it
    #expect(defaultStartBranch(try workspace(web)) == "main")
    let remoteOnly = WorkspaceInfo(folder: "/w", defaultBranch: "trunk", branches: [.init(name: "origin/trunk", remote: true)])
    #expect(defaultStartBranch(remoteOnly) == "origin/trunk")
    // detached with no default branch, or one the host did not list: the person is asked
    #expect(defaultStartBranch(WorkspaceInfo(folder: "/w", branches: [.init(name: "x", remote: false)])) == nil)
    #expect(defaultStartBranch(WorkspaceInfo(folder: "/w", defaultBranch: "main", branches: [.init(name: "x", remote: false)])) == nil)
}

@Test func thePickerHasTwoSectionsAndMarksTheCheckedOutBranchAndTagsTheDefault() throws {
    let picker = branchPicker(try workspace(carrier), now: Date(timeIntervalSince1970: 1_792_000_300), bundle: english.bundle, locale: english.locale)
    #expect(picker.local == [
        BranchRow(name: "main", checkedOut: true, isDefault: true, behind: 2), BranchRow(name: "feat/retry-sync", checkedOut: false, isDefault: false, ahead: 1),
        BranchRow(name: "wip/spike", checkedOut: false, isDefault: false, localOnly: true),
    ])
    #expect(picker.remote == [BranchRow(name: "origin/main", checkedOut: false, isDefault: true), BranchRow(name: "origin/feat/retry-sync", checkedOut: false, isDefault: false)])
    #expect(picker.fetched == "Fetched 5 minutes ago")
}

@Test func theGoldenFetchHasMoreBranchesAndALaterTime() throws {
    let before = try workspace(carrier), after = try workspace(carrier, in: "chat-fetch.json")
    #expect(after.branches.count == before.branches.count + 1 && (after.fetchedAt ?? 0) > (before.fetchedAt ?? 0))
}

@Test func aNameIsFreeOnlyWhenValidAndFreeAndOtherwiseCarriesTheHostsReason() throws {
    #expect(stateOfName(NameCheck(valid: true, free: true), bundle: english.bundle, locale: english.locale) == .free)
    let checks = try #require(golden("chat-names.json")["checks"] as? [String: Any])
    func state(_ name: String) throws -> NameState {
        stateOfName(try JSONDecoder().decode(NameCheck.self, from: JSONSerialization.data(withJSONObject: try #require(checks[name]))), bundle: english.bundle, locale: english.locale)
    }
    #expect(try state("fix-login") == .problem("A branch called carrier/fix-login already exists"))
    #expect(try state("Big_Name") == .problem("The name must start with a lowercase letter or a digit"))
    #expect(stateOfName(NameCheck(valid: false, free: false), bundle: english.bundle, locale: english.locale) == .problem("That name cannot be used"))
}

// The start of a worktree: the branch by its bare name and the side of it (Remote is `origin/<name>`, Local is `<name>`).

/// main on both sides, `local-only` never pushed, `remote-only` not checked out here, and `feat/retry-sync` on both.
private let sides = WorkspaceInfo(
    folder: "/w", branch: "main", defaultBranch: "main",
    branches: [
        .init(name: "main", remote: false), .init(name: "local-only", remote: false), .init(name: "feat/retry-sync", remote: false),
        .init(name: "origin/main", remote: true), .init(name: "origin/remote-only", remote: true), .init(name: "origin/feat/retry-sync", remote: true),
    ]
)

@Test func eachTabListsItsOwnSideSoABranchIsNeverOfferedTwice() {
    let picker = branchPicker(sides, bundle: english.bundle, locale: english.locale)
    #expect(picker.rows(.remote).map(\.name) == ["origin/main", "origin/remote-only", "origin/feat/retry-sync"])
    #expect(picker.rows(.local).map(\.name) == ["main", "local-only", "feat/retry-sync"])
    let names = picker.rows(.remote).map(\.name) + picker.rows(.local).map(\.name)
    #expect(Set(names).count == names.count)
}

@Test func aLocalBranchWithNoCounterpartOnOriginIsMarkedAndNothingElseIs() {
    let picker = branchPicker(sides, bundle: english.bundle, locale: english.locale)
    #expect(picker.rows(.local).map(\.localOnly) == [false, true, false])
    #expect(picker.rows(.remote).allSatisfy { $0.localOnly == false })
    // a search keeps the mark: it depends on the whole list, not on what matched
    #expect(branchPicker(sides, query: "local", bundle: english.bundle, locale: english.locale).rows(.local).map(\.localOnly) == [true])
}

@Test func aBranchOnOneSideOnlyIsCutFromThatSideWhateverTheSettingAndTheTabSay() {
    #expect(startPoint(picked: "local-only", in: sides, choice: .remote, setting: .remote) == StartPoint(branch: "local-only", side: .local))
    #expect(startPoint(picked: "remote-only", in: sides, choice: .local, setting: .local) == StartPoint(branch: "remote-only", side: .remote))
    #expect(StartPoint(branch: "remote-only", side: .remote).ref == "origin/remote-only" && StartPoint(branch: "local-only", side: .local).ref == "local-only")
}

@Test func aBranchNamedAsOriginSlashNameIsItsRemoteSideUntilATabIsChosen() {
    #expect(startPoint(picked: "origin/main", in: sides, choice: nil, setting: .local) == StartPoint(branch: "main", side: .remote))
    #expect(startPoint(picked: "origin/main", in: sides, choice: .local, setting: .local) == StartPoint(branch: "main", side: .local))
}

@Test func theChosenRowIsTheOneOfTheSideTheWorktreeIsCutFromAndOnlyInThatTab() {
    let point = StartPoint(branch: "main", side: .remote)
    let picker = branchPicker(sides, bundle: english.bundle, locale: english.locale)
    #expect(picker.rows(.remote).map { point.chooses($0, on: .remote) } == [true, false, false])
    #expect(picker.rows(.local).map { point.chooses($0, on: .local) } == [false, false, false])
    #expect(StartPoint(branch: "local-only", side: .local).chooses(picker.rows(.local)[1], on: .local))
    #expect(StartPoint(branch: "main", side: nil).chooses(picker.rows(.local)[0], on: .local) == false)
}

// Behind and not pushed: the counts of a local branch that has a counterpart on origin, and what the picker says of them.

@Test func theSummaryWarnsOfALocalBranchBehindOnlyWithLocalAndOfCommitsNotPushedOnlyWithRemote() throws {
    let info = try workspace(carrier)
    #expect(startWarning(StartPoint(branch: "main", side: .local), in: info, bundle: english.bundle, locale: english.locale) == "main is 2 commits behind origin/main, so the worktree starts without them.")
    #expect(startWarning(StartPoint(branch: "main", side: .remote), in: info, bundle: english.bundle, locale: english.locale) == nil, "Remote starts from the fresh branch: being behind is no problem")
    #expect(startWarning(StartPoint(branch: "feat/retry-sync", side: .remote), in: info, bundle: english.bundle, locale: english.locale) == "feat/retry-sync has 1 commit not pushed to origin/feat/retry-sync, so the worktree will not have it.")
    #expect(startWarning(StartPoint(branch: "feat/retry-sync", side: .local), in: info, bundle: english.bundle, locale: english.locale) == nil, "Local has the commits")
    #expect(startWarning(StartPoint(branch: "wip/spike", side: .local), in: info, bundle: english.bundle, locale: english.locale) == nil, "on neither: nothing to compare")
    #expect(startWarning(StartPoint(branch: "main", side: nil), in: info, bundle: english.bundle, locale: english.locale) == nil && startWarning(nil, in: info, bundle: english.bundle, locale: english.locale) == nil && startWarning(StartPoint(branch: "main", side: .local), in: nil, bundle: english.bundle, locale: english.locale) == nil)
    #expect(startWarning(StartPoint(branch: "main", side: .local), in: WorkspaceInfo(folder: "/w", branches: [.init(name: "main", remote: false, ahead: 0, behind: 1)]), bundle: english.bundle, locale: english.locale)?.hasPrefix("main is 1 commit behind") == true)
}

