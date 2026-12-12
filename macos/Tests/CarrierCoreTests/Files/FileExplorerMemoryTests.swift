import Foundation
import Testing
@testable import CarrierCore

// What the explorer keeps of each session between runs, and its width (docs/specs/file-explorer.md, "The panel", story 9), through the fixture host.

private let fixtures = testPaths().fixtures.path
private let tree = "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"
private let other = "a1b2c3d4-0000-4000-8000-000000000002"

private func suite() throws -> (UserDefaults, OptionsMemory, String) {
    let name = "carrier.tests.explorer.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    return (defaults, .stored(in: defaults), name)
}

@MainActor private func explorer(_ session: String = tree, of server: FixtureServer, memory: OptionsMemory) -> FileExplorerModel {
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    return FileExplorerModel(hosts: { _ in client }, key: SessionKey(host: ServerChoice.thisMacID, id: session), memory: memory)
}

@Test func theWidthTheExplorerTakesFollowsTheChoiceWithinWhatLeavesTheConversationItsRoom() {
    // nothing chosen: as before
    #expect(explorerWidth(detail: 1000, fileOpen: false) == 316)
    #expect(explorerWidth(detail: 1000, fileOpen: true) == 560)
    #expect(explorerWidth(detail: 2000, fileOpen: true) == 720)
    // a chosen width holds with no file open, and stays between the narrowest and the conversation's room
    #expect(explorerWidth(detail: 1000, fileOpen: false, wanted: 500) == 500)
    #expect(explorerWidth(detail: 1000, fileOpen: false, wanted: 100) == 316)
    #expect(explorerWidth(detail: 1000, fileOpen: false, wanted: 900) == 560)
    #expect(explorerWidth(detail: 2000, fileOpen: true, wanted: 1200) == 1200)
    // a narrow detail cannot go under the narrowest
    #expect(explorerWidth(detail: 600, fileOpen: true, wanted: 500) == 316)
    // filling takes the whole detail, whatever was chosen
    #expect(explorerWidth(detail: 1000, fileOpen: true, wanted: 400, filled: true) == 1000)
    // wide enough for the tree and the preview side by side, and narrow for one at a time
    #expect(explorerIsNarrow(explorerWidth(detail: 1000, fileOpen: false)))
    #expect(explorerIsNarrow(explorerWidth(detail: 1400, fileOpen: true, filled: true)) == false)
}

@Test func theTreeTakesWhatThePersonDraggedItToAndLeavesThePreviewItsRoom() {
    // nothing chosen: 230, as before
    #expect(explorerTreeWidth(panel: 720) == 230)
    // a chosen width holds, and stays between 160 and what leaves the preview 240
    #expect(explorerTreeWidth(panel: 720, wanted: 300) == 300)
    #expect(explorerTreeWidth(panel: 720, wanted: 50) == 160)
    #expect(explorerTreeWidth(panel: 720, wanted: 900) == 480)
    // a panel too small for both gives the tree its least and no more
    #expect(explorerTreeWidth(panel: 380) == 160)
    #expect(explorerTreeWidth(panel: 380, wanted: 300) == 160)
    // the default gives way when the panel is tight
    #expect(explorerTreeWidth(panel: 420) == 180)
}

@MainActor @Test func anExplorerIsFoundAsItWasLeftAfterTheAppRestarts() async throws {
    let (defaults, memory, name) = try suite()
    defer { defaults.removePersistentDomain(forName: name) }
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let before = explorer(of: server, memory: memory)
    await before.reveal("src/login/index.ts", line: 9)
    before.width = 480
    before.treeWidth = 280
    before.changedOnly = true
    before.isFilled = true

    // the app restarts: a model made from what was kept
    let after = explorer(of: server, memory: memory)
    #expect(after.isOpen && after.openFile == "src/login/index.ts" && after.selected == "src/login/index.ts")
    #expect(after.focus?.line == 9 && after.width == 480 && after.treeWidth == 280 && after.expanded == ["src", "src/login"])
    // the history, the filter and the search start over, and so does the fill
    #expect(after.changedOnly == false && after.isFilled == false)
    // the panel opens and reads what was left
    await after.load()
    #expect(after.file?.state == .text && after.rows.map(\.path).contains("src/login/index.ts"))

    // each session has its own
    let another = explorer(other, of: server, memory: memory)
    #expect(another.isOpen == false && another.openFile == nil && another.width == nil && another.treeWidth == nil && another.expanded.isEmpty)
}

@MainActor @Test func aFolderListedInThePreviewIsFoundAsAFolderAndNotAsAMissingFile() async throws {
    let (defaults, memory, name) = try suite()
    defer { defaults.removePersistentDomain(forName: name) }
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let before = explorer(of: server, memory: memory)
    await before.load()
    await before.goToFolder("src")
    #expect(before.previewsFolder && before.openFile == "src")

    let after = explorer(of: server, memory: memory)
    #expect(after.previewsFolder && after.openFile == "src")
    await after.load()
    // the folder's entries, not the file-missing state a read of a folder would give
    #expect(after.previewsFolder && after.file == nil && after.folderPreview != nil)

    // an old record, from before folders were kept, reads as a file
    #expect(try JSONDecoder().decode(ExplorerMemory.self, from: Data(#"{"isOpen":true,"file":"a.txt"}"#.utf8)).folder == false)
}

@MainActor @Test func theTabAndClosingTheFileAreKept() async throws {
    let (defaults, memory, name) = try suite()
    defer { defaults.removePersistentDomain(forName: name) }
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server, memory: memory)
    await files.load()
    await files.open("README.md")
    await files.selectTab(.changes)
    let again = explorer(of: server, memory: memory)
    #expect(again.openFile == "README.md" && again.tab == .changes)
    await again.load()
    #expect(again.shownTab == .changes && again.diffContent == .rows(cut: false))

    again.closeFile()
    again.isOpen = false
    #expect(explorer(of: server, memory: memory).openFile == nil && explorer(of: server, memory: memory).isOpen == false)
}

@MainActor @Test func aRememberedFileThatIsGoneShowsItsMissingState() async throws {
    let (defaults, memory, name) = try suite()
    defer { defaults.removePersistentDomain(forName: name) }
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    memory.saveExplorer(SessionKey(host: ServerChoice.thisMacID, id: tree), ExplorerMemory(isOpen: true, file: "gone.md"))
    let files = explorer(of: server, memory: memory)
    await files.load()
    #expect(files.openFile == "gone.md" && files.file?.state == .missing && files.fileProblem == nil)
}

@MainActor @Test func deletingASessionRemovesItsRecordAndAnExplorerThatOutlivesItWritesNone() async throws {
    let (defaults, memory, name) = try suite()
    defer { defaults.removePersistentDomain(forName: name) }
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let key = SessionKey(host: ServerChoice.thisMacID, id: tree)
    let explorers = FileExplorers(memory: memory) { _ in SessionsClient(socketPath: { server.sessionsSocketPath }) }
    let files = explorers.model(for: key)
    files.isOpen = true
    #expect(defaults.data(forKey: SessionMemoryKind.explorer.key(key)) != nil)

    // the app's wiring on a delete: the model is let go and the record removed
    let actions = SessionActions(hosts: { _ in nil }, log: { _ in })
    actions.forgetDeletedSessions(in: memory)
    explorers.forget(key)
    actions.didDeleteSession(key)
    #expect(defaults.data(forKey: SessionMemoryKind.explorer.key(key)) == nil)
    // a view that still holds it does not bring the record back
    files.width = 500
    #expect(defaults.data(forKey: SessionMemoryKind.explorer.key(key)) == nil)
    #expect(explorers.model(for: key) !== files && explorers.model(for: key).isOpen == false)
}

@Test func anOldRecordLacksNothingItsReaderNeeds() throws {
    let read = try JSONDecoder().decode(ExplorerMemory.self, from: Data(#"{"isOpen":true,"tab":"somethingNew"}"#.utf8))
    #expect(read == ExplorerMemory(isOpen: true))
}
