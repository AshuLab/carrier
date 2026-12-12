import Foundation
import Testing
@testable import CarrierCore

private let fixtures = testPaths().fixtures.path

// The Changes tab of the explorer's preview against the fixture host (chat-explorer.json, "diffs"): which files have it, and each state of a diff.

/// A session of chat-list.json that shows the made-up tree.
private let tree = "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"

@MainActor private func opened(_ path: String, in server: FixtureServer, session: String = tree) async -> FileExplorerModel {
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    let files = FileExplorerModel(hosts: { _ in client }, key: SessionKey(host: ServerChoice.thisMacID, id: session))
    await files.load()
    await files.open(path)
    return files
}

@MainActor @Test func aChangedFileHasTheTabAndAnotherOneDoesNot() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let changed = await opened("README.md", in: server)
    #expect(changed.hasChangesTab && changed.shownTab == .file)
    // the diff is read when the tab is chosen, not before
    #expect(changed.diff.reply == nil && changed.diffContent == .loading)
    await changed.selectTab(.changes)
    #expect(changed.shownTab == .changes && changed.diffContent == .rows(cut: false))
    #expect(changed.diff.rows.first?.sign == .hunk && changed.diff.rows.first?.text == "@@ -1,5 +1,6 @@")
    #expect(changed.diff.rows.contains { $0.sign == .removed } && changed.diff.rows.contains { $0.sign == .added })
    #expect(changed.changeOfOpenFile == SessionChange(path: "README.md", status: .modified, added: 12, removed: 3))

    let plain = await opened("empty.txt", in: server)
    #expect(plain.hasChangesTab == false && plain.shownTab == .file)
    await plain.selectTab(.changes)
    #expect(plain.shownTab == .file && plain.diff.reply == nil)

    // a folder whose changes are not tracked has no tab, whatever its files
    let untracked = await opened("README.md", in: server, session: "f6a7b8c9-5d4e-4f10-8b3c-4d5e6f7a8b06")
    #expect(untracked.hasChangesTab == false)
}

@MainActor @Test func aDeletedFileOpensOnItsRemovedLinesAndTheChoiceStaysWhileReadingTheNextFile() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = await opened("docs/old-notes.md", in: server)
    #expect(files.file?.state == .missing)
    #expect(files.shownTab == .changes && files.diffContent == .rows(cut: false))
    #expect(files.diff.rows.dropFirst().allSatisfy { $0.sign == .removed })

    // choosing the file again, then the next changed file: the tab is the one chosen
    await files.selectTab(.file)
    #expect(files.shownTab == .file)
    await files.selectTab(.changes)
    await files.open("package.json")
    #expect(files.shownTab == .changes && files.diff.rows.contains { $0.text.contains("generate.ts --write") })
    // a file that has no changes shows its text, and the choice waits for the next one that has
    await files.open("empty.txt")
    #expect(files.shownTab == .file)
    await files.open("README.md")
    #expect(files.shownTab == .changes && files.diff.reply != nil)
    // someone reading the text of a file goes on reading text: a deleted file apart, whose text is gone
    await files.selectTab(.file)
    await files.open("package.json")
    #expect(files.shownTab == .file && files.diff.reply == nil)
    await files.open("docs/old-notes.md")
    #expect(files.shownTab == .changes)
    files.closeFile()
    #expect(files.tab == nil && files.diff == FileDiffState())
}

@MainActor @Test func eachStateOfADiffIsToldApart() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    func content(_ path: String) async -> FileDiffContent {
        let files = await opened(path, in: server)
        await files.selectTab(.changes)
        return files.diffContent
    }
    #expect(await content(".gitignore") == .noChanges)
    #expect(await content("backup.bin") == .binary)
    #expect(await content("AGENTS.md") == .tooBig)
    #expect(await content("server.log") == .rows(cut: true))
    #expect(await content("release.sh") == .rows(cut: false))
    guard case .problem(.failed) = await content("locked.txt") else { throw FixtureError.unreadable("a refused diff is a problem that failed") }
}

@MainActor @Test func theDiffOfAProbableSecretComesOnlyWhenAskedAndTheNextFileAsksAgain() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = await opened(".env.local", in: server)
    await files.selectTab(.changes)
    #expect(files.diffContent == .secret && files.diff.rows.isEmpty)
    await files.showDiffSecret()
    #expect(files.diffContent == .rows(cut: false) && files.diff.rows.contains { $0.text.contains("API_URL") })
    // a read again keeps showing it
    await files.load()
    #expect(files.diffContent == .rows(cut: false))
    await files.open("README.md")
    await files.open(".env.local")
    await files.selectTab(.changes)
    #expect(files.diffContent == .secret)
}

@MainActor @Test func aHostThatStopsLeavesTheDiffAsItWasUnderItsProblem() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    var down = false
    let files = FileExplorerModel(hosts: { _ in down ? nil : client }, key: SessionKey(host: ServerChoice.thisMacID, id: tree))
    await files.load()
    await files.open("README.md")
    await files.selectTab(.changes)
    let before = files.diff.rows
    #expect(before.isEmpty == false)
    down = true
    await files.open("README.md")
    #expect(files.diff.rows == before && files.diff.problem == .hostDown)
    #expect(files.diffContent == .rows(cut: false))
    down = false
    await files.load()
    #expect(files.diff.problem == nil && files.diff.rows == before)
}

@Test func everyDiffOfTheGoldenFileDecodes() throws {
    let data = try Data(contentsOf: testPaths().fixtures.appendingPathComponent("chat-explorer.json"))
    let golden = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let diffs = try #require(golden["diffs"] as? [String: [String: Any]])
    let changed = try #require(golden["changes"] as? [String: Any])["files"] as? [[String: Any]]
    // every changed file has an answer of its own, or the default one
    #expect(diffs["*"] != nil)
    for (path, diff) in diffs where diff["rows"] != nil {
        let decoded = try JSONDecoder().decode(SessionFileDiff.self, from: JSONSerialization.data(withJSONObject: diff))
        #expect(decoded.note == nil || decoded.rows.isEmpty, "\(path)")
        if let shown = diff["shown"] { _ = try JSONDecoder().decode(SessionFileDiff.self, from: JSONSerialization.data(withJSONObject: shown)) }
    }
    #expect(changed?.contains { $0["status"] as? String == "D" } == true)
}
