import Foundation
import Testing
@testable import CarrierCore

// Finding a file by name in the explorer's model against the fixture host (docs/specs/file-explorer.md, story 6): the tree's filter and the search the quick open holds.

private let fixtures = testPaths().fixtures.path
private let tree = "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"

@MainActor private func explorer(_ session: String = tree, of server: FixtureServer) -> FileExplorerModel {
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    return FileExplorerModel(hosts: { _ in client }, key: SessionKey(host: ServerChoice.thisMacID, id: session))
}

@MainActor @Test func theFilterListsWhatTheHostFoundInItsOrderWithTheChangeMarksAndTheFolderOfEach() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    #expect(files.filter.content == .idle && files.filter.isActive == false)

    files.filter.type("login")
    #expect(files.filter.content == .loading)
    await files.filter.ask()
    #expect(files.filter.content == .results)
    #expect(files.foundRows.map(\.path).prefix(4) == ["src/login/index.ts", "src/login/session.ts", "src/login/index.test.ts", "src/login/session.test.ts"])
    #expect(files.foundRows.first?.detail == "src/login" && files.foundRows.first?.name == "index.ts")
    // a file of the root has no folder to say, and a changed one carries its mark
    files.filter.type("readme")
    await files.filter.ask()
    #expect(files.foundRows.map { [$0.path, $0.detail ?? "-", $0.mark?.rawValue ?? "-"] } == [["README.md", "-", "M"]])
}

@MainActor @Test func nothingFoundSaysSoAndClearingBringsTheTreeBack() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    files.filter.type("zzz")
    #expect(files.filter.content == .loading)
    await files.filter.ask()
    #expect(files.filter.content == .noMatch && files.foundRows.isEmpty)
    files.filter.clear()
    #expect(files.filter.content == .idle && files.filter.query.isEmpty && files.filter.isActive == false)
    #expect(files.rows.isEmpty == false)
    // words with nothing but spaces are nothing typed
    files.filter.type("   ")
    #expect(files.filter.isActive == false && files.filter.query.isEmpty)
}

@MainActor @Test func aSearchAskedAgainKeepsWhatItShowedUntilTheHostAnswers() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    files.filter.type("login")
    await files.filter.ask()
    let shown = files.foundRows
    files.filter.type("login ses")
    // not asked yet: the rows of the words before it stay
    #expect(files.filter.content == .results && files.foundRows == shown)
    await files.filter.ask()
    #expect(files.filter.query == "login ses")
}

@MainActor @Test func theRowsOfEarlierWordsAreNotTheAnswerForTheWordsTypedNow() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    let quick = files.makeSearch()
    #expect(quick.isAnswered == false)
    quick.type("login")
    #expect(quick.isAnswered == false)
    await quick.ask()
    #expect(quick.isAnswered && quick.matches.isEmpty == false)
    // typing more: the old rows stay on screen but they are not its answer, so Return must not open the top one
    quick.type("login ses")
    #expect(quick.content == .results && quick.isAnswered == false)
    await quick.ask()
    #expect(quick.isAnswered)
    // words that differ only by spaces around them are the same words
    quick.type("  login ses ")
    #expect(quick.isAnswered)
}

@MainActor @Test func aCutAnswerEndsWithANoteAndFiftyFilesAtMost() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    files.filter.type("item")
    await files.filter.ask()
    #expect(files.filter.matches.count == SessionSearchReply.most && files.filter.cut)
    #expect(files.foundRows.last?.kind == .searchCut(shown: 50) && files.foundRows.last?.selectable == false)
}

@MainActor @Test func aFileFoundOpensInThePreviewAndTheTreeOpensDownToItWhileTheListStays() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    files.filter.type("login")
    await files.filter.ask()
    await files.openFound("src/login/session.ts")
    #expect(files.openFile == "src/login/session.ts" && files.selected == "src/login/session.ts" && files.file?.state == .text)
    #expect(files.expanded == ["src", "src/login"])
    #expect(files.filter.content == .results)
    // the keyboard walks the found files and Return opens the one chosen
    await files.pressFound(.home)
    #expect(files.selected == "src/login/index.ts")
    await files.pressFound(.down)
    #expect(files.selected == "src/login/session.ts")
    await files.pressFound(.up)
    await files.pressFound(.activate)
    #expect(files.openFile == "src/login/index.ts")
    // a link of the conversation shows the tree: it leaves the filter
    await files.reveal("README.md")
    #expect(files.filter.isActive == false && files.openFile == "README.md")
}

@MainActor @Test func theQuickOpensOwnSearchIsApartFromTheFiltersAndRevealsInThePanel() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    #expect(files.isOpen == false)
    let quick = files.makeSearch()
    quick.type("env")
    await quick.ask()
    #expect(quick.matches == [".env.local"] && files.filter.isActive == false)
    // picking opens the panel if it was closed, the tree down to the file and the file
    await files.reveal(try #require(quick.matches.first))
    #expect(files.isOpen && files.openFile == ".env.local")
}

@MainActor @Test func aSearchThatTheHostCannotAnswerSaysWhyAloneAndNothingOfBeforeStaysBesideIt() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    files.filter.type("login")
    await files.filter.ask()
    files.filter.type("locked")
    await files.filter.ask()
    guard case .problem(.failed) = files.filter.content else { throw FixtureError.unreadable("\(files.filter.content)") }
    #expect(files.foundRows.isEmpty)
    // the next words are asked again
    files.filter.type("readme")
    await files.filter.ask()
    #expect(files.filter.content == .results)

    // an older host does not know the request; a host that does not answer is down
    let older = explorer("a1000000-0000-4000-8000-000000000002", of: server)
    older.filter.type("a")
    await older.filter.ask()
    #expect(older.filter.content == .problem(.olderHost))
    let down = FileExplorerModel(hosts: { _ in nil }, key: SessionKey(host: ServerChoice.thisMacID, id: tree))
    down.filter.type("a")
    await down.filter.ask()
    #expect(down.filter.content == .problem(.hostDown))
}

@MainActor @Test func aSearchOnItsWayWaitsAndTheWordsTypedAfterItDropItsAnswer() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    files.filter.type("slow")
    #expect(files.filter.content == .loading)
    // the host never answers "slow": the words change before it gives up
    let slow = Task { await files.filter.ask() }
    try await Task.sleep(for: .milliseconds(50))
    files.filter.type("readme")
    await files.filter.ask()
    #expect(files.filter.matches == ["README.md"])
    slow.cancel()
}

@Test func theAnswerOfTheGoldenFileDecodesAndHoldsAtMostFifty() throws {
    let data = try Data(contentsOf: testPaths().fixtures.appendingPathComponent("chat-explorer.json"))
    let golden = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    for (query, reply) in try #require(golden["search"] as? [String: [String: Any]]) where reply["matches"] != nil {
        let decoded = try JSONDecoder().decode(SessionSearchReply.self, from: JSONSerialization.data(withJSONObject: reply))
        #expect(decoded.matches.count <= SessionSearchReply.most, "\(query)")
    }
}

@Test func theRowsOfAListOfFilesAreFlatAndNeedNoTree() {
    let rows = fileSearchRows(["a.txt", "docs/b.md"], cut: false, changes: [SessionChange(path: "docs/b.md", status: .added)])
    #expect(rows.map(\.depth) == [0, 0] && rows.map(\.kind) == [.file, .file] && rows.map(\.mark) == [nil, .added])
    #expect(fileSearchRows([], cut: true).map(\.kind) == [.searchCut(shown: 0)])
}
