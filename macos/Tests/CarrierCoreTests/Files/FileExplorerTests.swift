import Foundation
import Testing
@testable import CarrierCore

private let fixtures = testPaths().fixtures.path

// The explorer's model against the fixture host: every state of the panel (chat-explorer.json), and the pure tree.

/// A session of chat-list.json that shows the made-up tree; the others below show the state chat-explorer.json gives them.
private let tree = "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"

@MainActor private func explorer(_ session: String = tree, of server: FixtureServer) -> FileExplorerModel {
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    return FileExplorerModel(hosts: { _ in client }, key: SessionKey(host: ServerChoice.thisMacID, id: session))
}

private func words(_ problem: FilesProblem?) -> String {
    switch problem {
    case .refused(let text), .failed(let text): text
    default: ""
    }
}

@MainActor @Test func theExplorerLoadsTheRootAndThenAFolderWhenItIsOpened() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    #expect(files.content == .loading && files.rows.isEmpty)

    await files.load()
    #expect(files.root == SessionRoot(name: "carrier", path: "/Users/dev/carrier", branch: "feat/file-explorer", git: true, tracked: true))
    #expect(files.content == .tree && files.problem == nil)
    #expect(files.folders.keys.sorted() == [""])
    #expect(files.rows.first { $0.name == ".env.local" }?.ignored == true)
    #expect(files.rows.first { $0.name == "release.sh" }?.kind == .file)
    // a link that leads to a folder opens; one that does not is a link
    #expect(files.rows.first { $0.name == "linked-docs" }?.kind == .folder(open: false))
    #expect(files.rows.first { $0.name == "escape" }?.kind == .link)

    await files.toggle("src")
    await files.toggle("src/sessions")
    #expect(files.rows.filter { $0.path.hasPrefix("src/sessions/") }.map { [$0.name, String($0.depth)] } == [["explorer.ts", "2"], ["server.ts", "2"]])
    await files.toggle("src")
    #expect(files.rows.contains { $0.path.hasPrefix("src/") } == false)

    await files.toggle("large")
    #expect(files.rows.last { $0.path == "large" }?.kind == .cut(shown: 3))
}

@MainActor @Test func showGeneratedBringsTheFoldersBack() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    #expect(files.rows.contains { $0.name == "node_modules" } == false)
    await files.setShowGenerated(true)
    #expect(files.rows.prefix(2).map(\.name) == ["dist", "node_modules"])
    await files.setShowGenerated(false)
    #expect(files.rows.contains { $0.name == "node_modules" } == false)

    let all = explorer("a1000000-0000-4000-8000-000000000001", of: server)
    await all.load()
    #expect(all.content == .allGenerated)
    await all.setShowGenerated(true)
    #expect(all.content == .tree)
}

@MainActor @Test func aFolderThatCannotBeReadIsClosedAndSaysWhy() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()

    await files.toggle("locked")
    guard case .failed = files.problem else { throw FixtureError.unreadable("\(String(describing: files.problem))") }
    #expect(files.expanded.isEmpty && files.content == .tree)

    await files.toggle("shared")
    guard case .refused = files.problem else { throw FixtureError.unreadable("\(String(describing: files.problem))") }
    #expect(words(files.problem).contains("leads out of"))
    #expect(files.expanded.isEmpty)

    // one that is gone is closed and what holds it is read again
    await files.toggle("moved")
    #expect(files.expanded.isEmpty && files.problem == nil && files.content == .tree)
}

@MainActor @Test func eachStateOfThePanelIsToldApart() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    func loaded(_ session: String) async -> FilesContent {
        let files = explorer(session, of: server)
        await files.load()
        return files.content
    }
    #expect(await loaded("c3d4e5f6-2a1b-4c8d-9e0f-1a2b3c4d5e03") == .empty)
    #expect(await loaded("a1000000-0000-4000-8000-000000000002") == .problem(.olderHost))
    #expect(await loaded("a1000000-0000-4000-8000-000000000004") == .problem(.folderGone))
    #expect(await loaded("9b8c7d6e-5f4a-4b3c-8d2e-1f0a9b8c7d07") == .problem(.hostDown))
    guard case .problem(.refused) = await loaded("no-such-session") else {
        Issue.record("a refused read is its own state")
        return
    }
}

@MainActor @Test func aHostThatStopsKeepsTheTreeUnderItsProblem() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    let files = explorer(of: server)
    await files.load()
    server.stop()
    await files.load()
    #expect(files.content == .tree && files.problem == .hostDown)
}

@MainActor @Test func aFilePickedInTheTreeOpensAsRowsAndStaysAsTheHostStops() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    // gone on demand: a stopped fixture can still answer on the connection it had
    var down = false
    let files = FileExplorerModel(hosts: { _ in down ? nil : client }, key: SessionKey(host: ServerChoice.thisMacID, id: tree))
    await files.load()

    await files.pick(try #require(files.rows.first { $0.name == "package.json" }))
    #expect(files.openFile == "package.json" && files.selected == "package.json")
    #expect(files.file?.state == .text && files.lines.first?.number == 1 && files.fileProblem == nil)
    #expect(files.waysOut == FileWaysOut())

    // Return does what a click does
    files.selected = "README.md"
    await files.press(.activate)
    #expect(files.openFile == "README.md" && files.lines.first?.tokens.first?.text == "# carrier")

    down = true
    await files.open("README.md")
    #expect(files.file?.state == .text && files.lines.isEmpty == false && files.fileProblem == .hostDown)
    await files.open("package.json")
    #expect(files.file == nil && files.lines.isEmpty && files.fileProblem == .hostDown)
    files.closeFile()
    #expect(files.openFile == nil && files.fileProblem == nil)
}

@MainActor @Test func eachStateOfAFileIsToldApartAndASecretComesOnlyWhenAsked() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()

    let states: [(String, SessionFile.State)] = [
        (".env.local", .secret), ("setup.pkg", .app), ("backup.bin", .binary), ("docs/broken.png", .binary), ("wallpaper.png", .tooLarge), ("empty.txt", .empty), ("gone.md", .missing), ("escape", .outside),
    ]
    for (path, state) in states {
        await files.open(path)
        #expect(files.file?.state == state && files.lines.isEmpty && files.fileProblem == nil, "\(path)")
    }
    await files.open("server.log")
    #expect(files.file?.cut == true && files.lines.count == 3)

    await files.open(".env.local")
    #expect(files.file?.text == nil && files.waysOut.finder?.path == "/Users/dev/carrier/.env.local" && files.waysOut.open == nil)
    await files.showSecret()
    #expect(files.file?.state == .text && files.lines.isEmpty == false)
    // a read again keeps showing it; another file, and back, asks again
    await files.load()
    #expect(files.file?.state == .text)
    await files.open("README.md")
    await files.open(".env.local")
    #expect(files.file?.state == .secret)

    await files.open("locked.txt")
    guard case .failed = files.fileProblem else { throw FixtureError.unreadable("\(String(describing: files.fileProblem))") }
    #expect(files.file == nil)
}

@MainActor @Test func anAppBundleOpensAsAFolderAndSaysInThePreviewThatItIsAnApp() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    await files.pick(FileTreeRow(path: "setup.pkg", depth: 0, kind: .folder(open: false)))
    #expect(files.expanded == [] && files.openFile == "setup.pkg" && files.file?.state == .app)
}

@Test func aTextIsSplitIntoNumberedRowsWithItsColours() {
    let lines = codeLines("let a = 1\r\n// b\r\n\n/* c\nd */\n", path: "src/a.swift")
    #expect(lines.map(\.number) == [1, 2, 3, 4, 5] && lines.map(\.id) == [0, 1, 2, 3, 4])
    #expect(lines[0].tokens.first == CodeToken(text: "let", kind: .keyword))
    #expect(lines[1].tokens == [CodeToken(text: "// b", kind: .comment)] && lines[2].tokens.isEmpty)
    // a comment over two lines colours both
    #expect(lines[3].tokens == [CodeToken(text: "/* c", kind: .comment)] && lines[4].tokens == [CodeToken(text: "d */", kind: .comment)])
    #expect(codeLines("let a", path: "notes").first?.tokens == [CodeToken(text: "let a", kind: .plain)])
    // a line too long for one row goes on in rows with no number
    let long = codeLines("abcdefg\n\th", path: "a.txt", width: 3)
    #expect(long.map(\.number) == [1, nil, nil, 2])
    #expect(long.map { $0.tokens.map(\.text).joined() } == ["abc", "def", "g", "\th"] && long[3].columns == 5)
}

@Test func theWaysOutOfAFileAreThisMacsAndOpenOnlyWhatAClickWouldOpen() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("explorer-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    for name in ["shot.png", "tool.sh", "setup.pkg"] { try Data("x".utf8).write(to: folder.appendingPathComponent(name)) }
    func ways(_ state: SessionFile.State, _ path: String, host: String = ServerChoice.thisMacID) -> (Bool, Bool) {
        let out = fileWaysOut(state, path: path, root: folder.path, host: host)
        return (out.finder != nil, out.open != nil)
    }
    #expect(ways(.binary, "shot.png") == (true, true) && ways(.tooLarge, "shot.png") == (true, true))
    #expect(ways(.binary, "tool.sh") == (true, false) && ways(.binary, "setup.pkg") == (true, false))
    for state in [SessionFile.State.secret, .app, .empty, .outside] { #expect(ways(state, "shot.png") == (true, false), "\(state)") }
    for state in [SessionFile.State.text, .missing] { #expect(ways(state, "shot.png") == (false, false), "\(state)") }
    #expect(ways(.binary, "shot.png", host: "remote") == (false, false))
}

@Test func theExplorerWidensForAFileAsFarAsTheConversationKeepsItsRoom() {
    #expect(explorerWidth(detail: 1400, fileOpen: false) == 316)
    #expect(explorerWidth(detail: 1400, fileOpen: true) == 720 && explorerIsNarrow(720) == false)
    #expect(explorerWidth(detail: 940, fileOpen: true) == 500 && explorerIsNarrow(500))
    #expect(explorerWidth(detail: 600, fileOpen: true) == 316)
}

@Test func everyFolderOfTheGoldenFileDecodes() throws {
    let data = try Data(contentsOf: testPaths().fixtures.appendingPathComponent("chat-explorer.json"))
    let golden = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    func decode<Value: Decodable>(_ type: Value.Type, _ value: Any?) throws -> Value {
        try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: try #require(value)))
    }
    _ = try decode(SessionRoot.self, golden["root"])
    _ = try decode(SessionFolder.self, golden["generated"])
    _ = try decode(SessionChanges.self, golden["changes"])
    for (path, content) in try #require(golden["files"] as? [String: [String: Any]]) where content["state"] != nil {
        #expect(throws: Never.self, "\(path)") { try decode(SessionFile.self, content) }
        if let shown = content["shown"] { #expect(throws: Never.self, "\(path)") { try decode(SessionFile.self, shown) } }
    }
    for (path, listing) in try #require(golden["folders"] as? [String: [String: Any]]) where listing["entries"] != nil {
        #expect(throws: Never.self, "\(path)") { try decode(SessionFolder.self, listing) }
    }
}

@MainActor @Test func theChangedFilesAreMarkedCountedAndListedByTheFilter() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    #expect(files.changes?.total == 14)
    #expect(files.rows.first { $0.path == "README.md" }?.mark == .modified)
    #expect(files.rows.first { $0.path == "release.sh" }?.mark == .added)
    #expect(files.rows.first { $0.path == "src" }.map { [$0.holdsChanges, $0.mark != nil] } == [true, false])
    #expect(files.rows.first { $0.path == ".github" }?.holdsChanges == false)
    #expect(files.rows.contains { $0.mark == .deleted } == false)

    files.changedOnly = true
    #expect(files.content == .tree)
    #expect(files.rows.count == 14 && files.rows.allSatisfy { $0.depth == 0 && $0.kind == .file })
    #expect(files.rows.first { $0.mark == .deleted }.map { [$0.path, $0.detail ?? ""] } == ["docs/old-notes.md", "docs"])
    #expect(files.rows.map { $0.name.lowercased() } == files.rows.map { $0.name.lowercased() }.sorted())
    await files.press(.home)
    #expect(files.selected == files.rows.first?.path)
}

@MainActor @Test func eachStateOfTheChangesIsToldApart() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    func filtered(_ session: String) async -> FileExplorerModel {
        let files = explorer(session, of: server)
        files.changedOnly = true
        await files.load()
        return files
    }
    #expect(await filtered("a1000000-0000-4000-8000-000000000009").content == .noChanges)

    // not tracked: the filter does not apply, and nothing is marked or counted
    let untracked = await filtered("f6a7b8c9-5d4e-4f10-8b3c-4d5e6f7a8b06")
    #expect(untracked.content == .tree && untracked.changes == nil)
    #expect(untracked.rows.contains { $0.mark != nil || $0.holdsChanges } == false)
    await untracked.toggle("src")
    #expect(untracked.changes == nil)

    let failed = await filtered("a1000000-0000-4000-8000-000000000006")
    guard case .problem(.changesFailed) = failed.content else { throw FixtureError.unreadable("\(failed.content)") }

    let cut = await filtered("a1000000-0000-4000-8000-000000000005")
    #expect(cut.changes?.total == 2431)
    #expect(cut.rows.last?.kind == .changesCut(shown: 2))
}

private func entry(_ name: String, _ kind: SessionEntry.Kind = .file) -> SessionEntry {
    SessionEntry(name: name, kind: kind, size: 0, modifiedAt: 0)
}

@Test func theKeysWalkTheTreeAsATreeDoes() {
    let folders = [
        "": SessionFolder(entries: [entry("a", .folder), entry("b")]),
        "a": SessionFolder(entries: [entry("c")], truncated: true),
    ]
    let closed = fileTreeRows(folders: folders, expanded: [])
    let open = fileTreeRows(folders: folders, expanded: ["a"])
    #expect(closed.map(\.path) == ["a", "b"] && open.map(\.path) == ["a", "a/c", "a", "b"])
    #expect(Set(open.map(\.id)).count == open.count)
    #expect(fileTreeRows(folders: folders, expanded: ["a", "a/c"]).count == 4)

    #expect(fileTreeStep(.down, rows: open, selected: nil) == .select("a"))
    #expect(fileTreeStep(.end, rows: open, selected: nil) == .select("b"))
    #expect(fileTreeStep(.down, rows: open, selected: "a/c") == .select("b"))  // the cut note is passed over
    #expect(fileTreeStep(.up, rows: open, selected: "a") == .stay)
    #expect(fileTreeStep(.home, rows: open, selected: "b") == .select("a"))
    #expect(fileTreeStep(.right, rows: closed, selected: "a") == .toggle("a"))
    #expect(fileTreeStep(.right, rows: open, selected: "a") == .select("a/c"))
    #expect(fileTreeStep(.right, rows: open, selected: "b") == .stay)
    #expect(fileTreeStep(.left, rows: open, selected: "a/c") == .select("a"))
    #expect(fileTreeStep(.left, rows: open, selected: "a") == .toggle("a"))
    #expect(fileTreeStep(.activate, rows: closed, selected: "a") == .toggle("a"))
    #expect(fileTreeStep(.activate, rows: closed, selected: "b") == .stay)
    #expect(fileTreeStep(.down, rows: [], selected: nil) == .stay)
}
