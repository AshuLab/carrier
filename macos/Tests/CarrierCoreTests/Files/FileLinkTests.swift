import Foundation
import Testing
@testable import CarrierCore

// The link resolver (docs/specs/file-explorer.md, stories 12 and 13): what a click on a name of the conversation does for every kind of answer, and the store that asks the host.

private let here = ServerChoice.thisMacID
private let elsewhere = "2F4C1A9E-0000-4000-8000-000000000001"
private let inside = SessionLink(name: "src/a.ts:42", kind: .file, inside: true, path: "src/a.ts", line: 42)
private let folder = SessionLink(name: "docs/", kind: .folder, inside: true, path: "docs")
private let outside = SessionLink(name: "~/notes.md", kind: .file, inside: false, path: "/Users/me/notes.md")
private let shows: (URL, Bool) -> FileClick = { _, command in command ? .open : .reveal }

private func action(_ link: SessionLink, host: String = here, folder: String? = "/work", option: Bool = false, command: Bool = false, click: @escaping (URL, Bool) -> FileClick = shows) -> FileLinkAction? {
    fileLinkAction(link, host: host, folder: folder, option: option, command: command, click: click)
}

@Test func aClickInsideTheFolderOpensTheExplorerAtTheFileAndItsLineOnEveryHost() {
    #expect(action(inside) == .explorer(path: "src/a.ts", line: 42, folder: false))
    #expect(action(inside, host: elsewhere, folder: nil) == .explorer(path: "src/a.ts", line: 42, folder: false))
    // a folder is expanded in the tree
    #expect(action(folder) == .explorer(path: "docs", line: nil, folder: true))
    #expect(action(folder, host: elsewhere) == .explorer(path: "docs", line: nil, folder: true))
}

@Test func onThisMacOptionShowsAnyLinkInFinderAndCommandKeepsOpeningWhatItOpened() {
    let note = URL(fileURLWithPath: "/work/src/a.ts")
    #expect(action(inside, option: true) == .reveal(note))
    #expect(action(outside, option: true) == .reveal(URL(fileURLWithPath: "/Users/me/notes.md")))
    #expect(action(inside, command: true) == .open(note))
    // what could run is shown and not opened, as `fileClick` says
    #expect(action(inside, command: true, click: { _, _ in .reveal }) == .reveal(note))
    // a folder's own path is the session's folder
    #expect(action(SessionLink(name: ".", kind: .folder, inside: true, path: ""), option: true) == .reveal(URL(fileURLWithPath: "/work")))
    // Finder wins when both keys are held, which is the one that never runs anything
    #expect(action(inside, option: true, command: true) == .reveal(note))
}

@Test func aClickOutsideTheFolderShowsItInFinderWithNoNoticeOnThisMacAndIsNoLinkElsewhere() {
    #expect(action(outside) == .reveal(URL(fileURLWithPath: "/Users/me/notes.md")))
    #expect(action(outside, command: true) == .open(URL(fileURLWithPath: "/Users/me/notes.md")))
    #expect(isFileLink(outside, host: here) && isFileLink(outside, host: elsewhere) == false)
    #expect(action(outside, host: elsewhere) == nil)
    #expect(action(outside, host: elsewhere, option: true, command: true) == nil)
    // on another host Finder is never asked, whatever the keys: the file is not on this Mac
    #expect(action(inside, host: elsewhere, option: true) == .explorer(path: "src/a.ts", line: 42, folder: false))
    #expect(action(inside, host: elsewhere, command: true) == .explorer(path: "src/a.ts", line: 42, folder: false))
}

@Test func aSessionOfThisMacWithNoKnownFolderStillOpensTheExplorerButHasNothingToShowInFinder() {
    #expect(action(inside, folder: nil) == .explorer(path: "src/a.ts", line: 42, folder: false))
    #expect(action(inside, folder: nil, option: true) == .explorer(path: "src/a.ts", line: 42, folder: false))
    #expect(action(inside, folder: "relative") == .explorer(path: "src/a.ts", line: 42, folder: false))
}

@Test func theLinkOfANameKeepsItWhateverItHolds() {
    for name in ["src/a.ts:42", "my notes & more.md", "100%/a?b=c#d.md", "ñandú/é.txt", "/tmp/x/", "~/a b.md"] {
        #expect(fileLinkName(fileLinkURL(name)) == name)
        #expect(fileLinkURL(name).isFileURL == false && fileLinkURL(name).scheme == "carrier-file")
    }
    #expect(fileLinkName(URL(string: "https://example.com/?n=a")!) == nil)
    #expect(fileLinkName(URL(fileURLWithPath: "/tmp/a")) == nil)
}

// the store, against the fixture host

private let fixtures = testPaths().fixtures.path
private let tree = "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"

@MainActor private func store(of server: FixtureServer, session: String = tree) -> FileLinks {
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    return FileLinks(hosts: { _ in client }, key: SessionKey(host: here, id: session))
}

@MainActor @Test func theNamesOfAMessageAreAskedTogetherAndOnlyTheOnesTheHostHasAreLinks() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let links = store(of: server)
    await links.ask(["README.md", "src/login/index.ts:9", "nothing.ts", "~/notes.md"])
    #expect(links.found.keys.sorted() == ["README.md", "src/login/index.ts:9", "~/notes.md"])
    #expect(links.found["src/login/index.ts:9"] == SessionLink(name: "src/login/index.ts:9", kind: .file, inside: true, path: "src/login/index.ts", line: 9))
    #expect(links.found["~/notes.md"]?.inside == false)
    #expect(links.link(for: "README.md")?.path == "README.md" && links.link(for: "nothing.ts") == nil)
}

@MainActor @Test func aNameDrawnForTheFirstTimeIsAskedOnceWithTheOthersOfItsPassAndRemembered() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let links = store(of: server)
    // one pass of drawing: nothing is known yet, and the answer comes after it
    #expect(links.link(for: "README.md") == nil && links.link(for: "docs/") == nil && links.link(for: "none.md") == nil)
    for _ in 0..<100 where links.found.count < 2 { try await Task.sleep(for: .milliseconds(20)) }
    #expect(links.found.keys.sorted() == ["README.md", "docs/"])
    #expect(links.link(for: "README.md")?.kind == .file && links.link(for: "docs/")?.kind == .folder)
}

@MainActor @Test func aNameThatWasNotThereIsAskedAgainWhenTheTurnEndsAndAFoundOneIsNot() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let links = store(of: server)
    await links.ask(["later.md", "README.md"])
    #expect(links.found.keys.sorted() == ["README.md"] && server.sessionsRequests["sessionLinks"] == 1)
    // remembered: the same names are not sent again
    await links.ask(["later.md", "README.md"])
    #expect(server.sessionsRequests["sessionLinks"] == 1)
    // the turn ended: the name that was not there is sent again, alone
    links.turnEnded()
    for _ in 0..<100 where server.sessionsRequests["sessionLinks"] != 2 { try await Task.sleep(for: .milliseconds(20)) }
    #expect(server.sessionsRequests["sessionLinks"] == 2)
}

@MainActor @Test func aTurnThatEndsWithEveryNameFoundAsksNothing() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let links = store(of: server)
    await links.ask(["README.md"])
    links.turnEnded()
    try await Task.sleep(for: .milliseconds(100))
    #expect(server.sessionsRequests["sessionLinks"] == 1)
}

@MainActor @Test func moreThanTheHostAnswersAtOnceGoesInBatchesOfTwoHundred() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let links = store(of: server)
    await links.ask((0..<450).map { "f\($0).ts" } + ["README.md"])
    #expect(server.sessionsRequests["sessionLinks"] == 3 && links.found.keys.sorted() == ["README.md"])
}

@MainActor @Test func aHostThatDoesNotAnswerOrIsOlderHasNoLinks() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    // "Wait for CI on the release": a host with an older Carrier, which refuses the request
    let older = store(of: server, session: "a1000000-0000-4000-8000-000000000002")
    await older.ask(["README.md"])
    #expect(older.found.isEmpty)
    let gone = FileLinks(hosts: { _ in nil }, key: SessionKey(host: elsewhere, id: tree))
    await gone.ask(["README.md"])
    #expect(gone.found.isEmpty)
}

@Test func everyLinkOfTheGoldenFileDecodesAndIsKnownByItsName() throws {
    let data = try Data(contentsOf: testPaths().fixtures.appendingPathComponent("chat-explorer.json"))
    let golden = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let links = try #require(golden["links"] as? [String: [String: Any]])
    #expect(links.isEmpty == false)
    for (name, link) in links {
        let decoded = try JSONDecoder().decode(SessionLink.self, from: JSONSerialization.data(withJSONObject: link))
        #expect(decoded.name == name, "\(name)")
        // a path outside the folder is absolute, and one inside it is not
        #expect(decoded.inside == (decoded.path.hasPrefix("/") == false), "\(name)")
    }
}
