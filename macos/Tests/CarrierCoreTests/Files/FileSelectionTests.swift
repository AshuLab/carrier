import Foundation
import Testing
@testable import CarrierCore

// Selecting lines of the open file and attaching them to the message (docs/macos/files.md): the pure rules of a click and a key, and the model against the fixture host
// with a conversation's box to take the chip.

private let fixtures = testPaths().fixtures.path
private let tree = "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"

@MainActor private func explorer(of server: FixtureServer, host: String = ServerChoice.thisMacID) -> FileExplorerModel {
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    return FileExplorerModel(hosts: { _ in client }, key: SessionKey(host: host, id: tree))
}

@MainActor private func box() -> ConversationModel { ConversationModel(hosts: { _ in nil }, key: SessionKey(thisMac: "s"), log: { _ in }) }

private func range(_ anchor: Int, _ head: Int) -> LineSelection { LineSelection(anchor: anchor, head: head) }

@Test func aClickSelectsALineAndShiftClickGoesOnFromWhereTheLastBegan() {
    #expect(lineSelection(afterClickOn: 3, extending: false, from: nil) == range(3, 3))
    #expect(lineSelection(afterClickOn: 6, extending: true, from: range(3, 3)) == range(3, 6))
    // upward, and again from the same anchor
    #expect(lineSelection(afterClickOn: 1, extending: true, from: range(3, 6)) == range(3, 1))
    #expect(range(3, 1).first == 1 && range(3, 1).last == 3 && range(3, 1).count == 3)
    // ⇧-click with nothing selected is a click, and a click on the only line selected lets go of it
    #expect(lineSelection(afterClickOn: 4, extending: true, from: nil) == range(4, 4))
    #expect(lineSelection(afterClickOn: 4, extending: false, from: range(4, 4)) == nil)
    // a click on one of several selects that one
    #expect(lineSelection(afterClickOn: 4, extending: false, from: range(3, 6)) == range(4, 4))
}

@Test func theArrowsMoveTheSelectionAndShiftGrowsIt() {
    // none selected: the first line, or the one a link took the person to
    #expect(lineSelection(after: .down, extending: false, from: nil, count: 5) == range(1, 1))
    #expect(lineSelection(after: .down, extending: true, from: nil, count: 5, start: 3) == range(3, 3))
    #expect(lineSelection(after: .down, extending: false, from: range(2, 2), count: 5) == range(3, 3))
    #expect(lineSelection(after: .down, extending: true, from: range(2, 2), count: 5) == range(2, 3))
    #expect(lineSelection(after: .up, extending: true, from: range(2, 4), count: 5) == range(2, 3))
    // the ends of the file hold
    #expect(lineSelection(after: .up, extending: false, from: range(1, 1), count: 5) == range(1, 1))
    #expect(lineSelection(after: .down, extending: true, from: range(2, 5), count: 5) == range(2, 5))
    #expect(lineSelection(after: .down, extending: false, from: nil, count: 0) == nil)
}

@Test func aSelectionIsCutToAFileThatGotShorter() {
    #expect(lineSelection(range(2, 9), within: 5) == range(2, 5))
    #expect(lineSelection(range(7, 9), within: 5) == nil)
    #expect(lineSelection(nil, within: 5) == nil)
}

@Test func theChipSaysThePathAndTheLines() {
    #expect(lineReference(path: "src/a.ts", selection: range(36, 38)) == "src/a.ts:36-38")
    #expect(lineReference(path: "src/a.ts", selection: range(38, 36)) == "src/a.ts:36-38")
    #expect(lineReference(path: "src/a.ts", selection: range(36, 36)) == "src/a.ts:36")
    #expect(lineReference(path: "src/a.ts") == "src/a.ts")
}

@Test func theChipGoesAtTheEndOfWhatIsTypedAndIsNotAddedTwice() {
    #expect(appendingChip("a.ts:3", to: "") == "a.ts:3 ")
    #expect(appendingChip("a.ts:3", to: "look at") == "look at a.ts:3 ")
    #expect(appendingChip("a.ts:3", to: "look at ") == "look at a.ts:3 ")
    #expect(appendingChip("a.ts:3", to: "see a.ts:3 and") == "see a.ts:3 and")
    // `a.ts:3` is not the chip when it is the start of `a.ts:36-38`
    #expect(appendingChip("a.ts:3", to: "a.ts:36-38 ") == "a.ts:36-38 a.ts:3 ")
    #expect(tokenSpans(in: "x a.ts:36-38 y a.ts:3", tokens: ["a.ts:3", "a.ts:36-38"]).map(\.token) == ["a.ts:36-38", "a.ts:3"])
}

@Test func aChipIsInTheBoxOnlyAsAWholeWord() {
    // the start of a longer chip is not the chip, though a pill is drawn for it (`tokenSpans` ends a word more loosely)
    #expect(appendingChip("a.ts:3", to: "a.ts:3-5 ") == "a.ts:3-5 a.ts:3 ")
    #expect(appendingChip("src/a.ts", to: "src/a.ts:3-5 ") == "src/a.ts:3-5 src/a.ts ")
    #expect(appendingChip("docs/a", to: "docs/a.md ") == "docs/a.md docs/a ")
    #expect(appendingChip("a.ts:3", to: "x.a.ts:3 ") == "x.a.ts:3 a.ts:3 ")
    // the same chip again, at the start, in the middle or at the end, is not added twice
    #expect(appendingChip("a.ts:3", to: "a.ts:3 ") == "a.ts:3 ")
    #expect(appendingChip("a.ts:3", to: "a.ts:3") == "a.ts:3")
    #expect(appendingChip("a.ts:3", to: "see\na.ts:3\tand") == "see\na.ts:3\tand")
    #expect(appendingChip("a.ts:3", to: "a.ts:3-5 a.ts:3 ") == "a.ts:3-5 a.ts:3 ")
}

@MainActor @Test func attachingTheStartOfAChipTheBoxHoldsAddsItAndKeepsTheOthersApart() {
    let message = box()
    message.attach(chip: "a.ts:3-5")
    message.attach(chip: "a.ts:3")
    #expect(message.draft == "a.ts:3-5 a.ts:3 " && message.lineChips == ["a.ts:3-5", "a.ts:3"])
    // a chip is still in the box only while its own words are: `a.ts:3` does not hold up when only `a.ts:3-5` is left
    message.draft = "a.ts:3-5 "
    message.attach(chip: "src/b.ts")
    #expect(message.lineChips == ["a.ts:3-5", "src/b.ts"] && message.draft == "a.ts:3-5 src/b.ts ")
    // the same chip twice stays one
    message.attach(chip: "src/b.ts")
    #expect(message.draft == "a.ts:3-5 src/b.ts " && message.lineChips == ["a.ts:3-5", "src/b.ts"])
}

@Test func theSelectedLinesAreCopiedAsTheFileHasThem() {
    func row(_ id: Int, _ number: Int?, _ text: String) -> CodeLine { CodeLine(id: id, number: number, tokens: [CodeToken(text: text, kind: .plain)], columns: text.count) }
    // line 2 went on in a second row, which has no number
    let rows = [row(0, 1, "one"), row(1, 2, "two "), row(2, nil, "and more"), row(3, 3, "three")]
    #expect(selectedLinesText(of: rows, range(2, 3)) == "two and more\nthree")
    #expect(selectedRows(of: rows, range(2, 2)) == [1, 2])
    #expect(selectedRows(of: rows, nil).isEmpty)
    #expect(lastLine(of: rows) == 3 && lastLine(of: []) == 0)
}

@Test func aProbableSecretIsNotOpenedByNameFromTheMenu() {
    for name in [".env", ".ENV.local", "server.pem", "a.key", "b.p12", "id_rsa", "id_ed25519", ".netrc"] { #expect(looksSecret(name), "\(name)") }
    for name in ["environment.ts", "env", "key.md", "monkey", "README.md", "id_rsa.pub"] { #expect(looksSecret(name) == false, "\(name)") }
}

@Test func theMenuOffersFinderAndOpenOnThisMacOnlyAndNotForWhatIsWithheld() {
    let opens: (URL) -> Bool = { _ in true }
    let mac = rowWaysOut(path: "src/a.ts", isFolder: false, root: "/Users/dev/carrier", host: ServerChoice.thisMacID, opens: opens)
    #expect(mac.finder?.path == "/Users/dev/carrier/src/a.ts" && mac.open?.path == "/Users/dev/carrier/src/a.ts")
    // a folder is shown in Finder and is not "opened" from a row: a click on it opens it in the tree
    let folder = rowWaysOut(path: "src", isFolder: true, root: "/Users/dev/carrier", host: ServerChoice.thisMacID, opens: opens)
    #expect(folder.finder != nil && folder.open == nil)
    // a probable secret, and what a click with ⌘ would not open (an app, a script), are shown in Finder only
    let secret = rowWaysOut(path: ".env.local", isFolder: false, root: "/Users/dev/carrier", host: ServerChoice.thisMacID, opens: opens)
    #expect(secret.finder != nil && secret.open == nil)
    let script = rowWaysOut(path: "run.sh", isFolder: false, root: "/Users/dev/carrier", host: ServerChoice.thisMacID, opens: { _ in false })
    #expect(script.finder != nil && script.open == nil)
    // another host's files are not on this Mac's disk
    #expect(rowWaysOut(path: "src/a.ts", isFolder: false, root: "/home/dev/carrier", host: "other", opens: opens) == FileWaysOut())
}

@MainActor @Test func linesSelectedInTheOpenFileBecomeAChipInTheBoxAndTheSelectionIsLetGo() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    let message = box()
    files.message = message
    await files.load()
    await files.open("README.md")
    #expect(files.selectedLines == nil)

    files.selectLine(2, extending: false)
    files.selectLine(4, extending: true)
    #expect(files.selectedLines == range(2, 4) && files.selectedReference == "README.md:2-4")
    #expect(files.selectedText?.hasPrefix("\nCarrier is a local orchestrator") == true)
    // a line the file does not have selects nothing
    files.selectLine(9, extending: false)
    #expect(files.selectedLines == range(2, 4))

    message.draft = "check"
    #expect(files.attachSelection())
    #expect(message.draft == "check README.md:2-4 " && message.lineChips == ["README.md:2-4"] && files.selectedLines == nil)
    // the host is told the words and no reference: the chip is text
    #expect(sentReferences(in: message.draft, picked: message.picked).isEmpty)

    // one line is `path:36`
    files.selectLine(3, extending: false)
    #expect(files.attachSelection() && message.draft == "check README.md:2-4 README.md:3 ")
    // the person removes a chip by deleting its words: the box draws only the ones the text still names
    message.draft = "check README.md:3 "
    files.selectLine(1, extending: false)
    #expect(files.attachSelection() && message.lineChips == ["README.md:3", "README.md:1"] && message.draft == "check README.md:3 README.md:1 ")
}

@MainActor @Test func theSelectionGoesWithTheFileAndNeedsABoxToBeAttached() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    await files.open("README.md")
    files.selectLine(2, extending: false)
    // no conversation open: nothing is attached and the selection stays
    #expect(files.attachSelection() == false && files.selectedLines == range(2, 2))
    files.moveSelection(.down, extending: true)
    #expect(files.selectedLines == range(2, 3))
    files.clearSelection()
    #expect(files.selectedLines == nil)

    files.selectLine(2, extending: false)
    await files.open("package.json")
    #expect(files.selectedLines == nil)
    files.selectLine(1, extending: false)
    files.closeFile()
    #expect(files.selectedLines == nil && files.selectedText == nil)
}

@MainActor @Test func aFileThatIsNotDrawnHasNoLinesButItsPathCanBeAttached() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    let message = box()
    files.message = message
    await files.load()
    // a probable secret is withheld until asked: no lines to select, and what is attached is the name, never the text
    await files.open(".env.local")
    files.selectLine(1, extending: false)
    #expect(files.selectedLines == nil && files.attachSelection() == false)
    #expect(files.attach(path: ".env.local") && message.draft == ".env.local ")

    // the Changes tab of a file draws a diff, not the lines
    await files.open("README.md")
    files.selectLine(1, extending: false)
    files.tab = .changes
    #expect(files.selectedLines == nil)
}

@MainActor @Test func theMenuOfARowNamesTheDiskOfThisMacOnly() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let here = explorer(of: server)
    await here.load()
    let row = try #require(here.rows.first { $0.name == "README.md" })
    #expect(here.waysOut(of: row).finder?.path == "/Users/dev/carrier/README.md")
    let secret = try #require(here.rows.first { $0.name == ".env.local" })
    #expect(here.waysOut(of: secret).finder != nil && here.waysOut(of: secret).open == nil)

    // a symbolic link may lead to a secret or out of the folder: Show in Finder only, never Open with
    let link = FileTreeRow(path: "README.md", depth: 0, kind: .link)
    #expect(here.waysOut(of: link).finder?.path == "/Users/dev/carrier/README.md" && here.waysOut(of: link).open == nil)
    #expect(rowWaysOut(path: "src/a.ts", isFolder: false, isLink: true, root: "/Users/dev/carrier", host: ServerChoice.thisMacID, opens: { _ in true }).open == nil)

    let remote = explorer(of: server, host: "other")
    await remote.load()
    if let row = remote.rows.first(where: { $0.name == "README.md" }) { #expect(remote.waysOut(of: row) == FileWaysOut()) }
}
