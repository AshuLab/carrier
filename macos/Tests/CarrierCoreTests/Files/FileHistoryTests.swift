import Foundation
import Testing
@testable import CarrierCore

// Back and forward through what was opened (docs/specs/file-explorer.md, story 7): the pure history, and the model's walk against the fixture host.

private let fixtures = testPaths().fixtures.path
private let tree = "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"

@MainActor private func explorer(of server: FixtureServer, memory: OptionsMemory = .none) -> FileExplorerModel {
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    return FileExplorerModel(hosts: { _ in client }, key: SessionKey(host: ServerChoice.thisMacID, id: tree), memory: memory)
}

private func place(_ path: String, line: Int? = nil, folder: Bool = false) -> FilePlace { FilePlace(path: path, folder: folder, line: line) }

@Test func theHistoryWalksBackAndForwardAndIsOffAtTheEnds() {
    var history = FileHistory()
    #expect(history.canGoBack == false && history.canGoForward == false && history.back() == nil && history.forward() == nil)
    history.visit(place("a"))
    history.visit(place("b"))
    history.visit(place("c"))
    #expect(history.canGoBack && history.canGoForward == false)
    #expect(history.back() == place("b") && history.back() == place("a") && history.back() == nil && history.canGoBack == false)
    #expect(history.canGoForward && history.forward() == place("b") && history.forward() == place("c") && history.forward() == nil)
}

@Test func openingSomethingNewDropsWhatWasAheadAndTheSameThingTwiceChangesNothing() {
    var history = FileHistory()
    for path in ["a", "b", "c"] { history.visit(place(path)) }
    history.visit(place("c"))
    #expect(history.places.count == 3)
    _ = history.back()
    _ = history.back()
    history.visit(place("d"))
    #expect(history.places == [place("a"), place("d")] && history.canGoForward == false)
    // the same file with no line is the one on view; at another line, or a folder of that name, it is something else
    history.visit(place("d"))
    #expect(history.places.count == 2)
    history.visit(place("d", line: 5))
    history.visit(place("d", line: 5))
    history.visit(place("d", line: 9))
    history.visit(place("d", folder: true))
    #expect(history.places.count == 5)
}

@Test func theHistoryKeepsTheLastFiftyPlaces() {
    var history = FileHistory()
    for number in 0..<(FileHistory.limit + 10) { history.visit(place("f\(number)")) }
    #expect(history.places.count == FileHistory.limit && history.places.first == place("f10") && history.index == FileHistory.limit - 1)
    var walked = 0
    while history.back() != nil { walked += 1 }
    #expect(walked == FileHistory.limit - 1)
}

@MainActor @Test func theModelWalksThroughWhatWasOpenedFromTheTreeALinkAndACrumb() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    #expect(files.canGoBack == false && files.canGoForward == false)
    await files.open("README.md")
    await files.reveal("src/login/index.ts", line: 9)
    await files.goToFolder("docs")
    await files.open("AGENTS.md")
    #expect(files.history.places == [place("README.md"), place("src/login/index.ts", line: 9), place("docs", folder: true), place("AGENTS.md")])

    await files.goBack()
    #expect(files.openFile == "docs" && files.previewsFolder && files.canGoForward)
    await files.goBack()
    #expect(files.openFile == "src/login/index.ts" && files.focus?.line == 9 && files.file?.state == .text && files.selected == "src/login/index.ts")
    await files.goBack()
    #expect(files.openFile == "README.md" && files.canGoBack == false && files.focus == nil)
    // going back opened nothing new
    #expect(files.history.places.count == 4 && files.canGoForward)
    await files.goBack()
    #expect(files.openFile == "README.md")
    await files.goForward()
    await files.goForward()
    await files.goForward()
    #expect(files.openFile == "AGENTS.md" && files.canGoForward == false)
    await files.goForward()
    #expect(files.openFile == "AGENTS.md")
}

@MainActor @Test func goingBackToAFileThatIsGoneShowsItsMissingState() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    await files.open("gone.md")
    await files.open("README.md")
    await files.goBack()
    #expect(files.openFile == "gone.md" && files.file?.state == .missing)
    await files.goForward()
    #expect(files.openFile == "README.md" && files.file?.state == .text)
}

@MainActor @Test func theHistoryStartsOverWithTheAppAndTheFileItWasLeftWithIsItsFirstPlace() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let name = "carrier.tests.history.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let memory = OptionsMemory.stored(in: defaults)
    let first = explorer(of: server, memory: memory)
    await first.load()
    await first.open("README.md")
    await first.open("AGENTS.md")
    #expect(first.canGoBack)

    let second = explorer(of: server, memory: memory)
    #expect(second.openFile == "AGENTS.md" && second.history.places == [place("AGENTS.md")] && second.canGoBack == false)
    await second.load()
    await second.open("README.md")
    #expect(second.canGoBack)
    await second.goBack()
    #expect(second.openFile == "AGENTS.md")
}
