import Foundation
import Testing
@testable import CarrierCore

private let fixtures = testPaths().fixtures.path

// Keeping the explorer current (docs/specs/file-explorer.md, "Following changes"): the model reads again when the host says something changed and says "this file changed", over the fixture host and over a host the test drives.

/// A session of chat-list.json that shows the made-up tree.
private let tree = "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"
/// A session whose folder is not tracked.
private let untracked = "f6a7b8c9-5d4e-4f10-8b3c-4d5e6f7a8b06"

@MainActor private func explorer(_ session: String = tree, of server: FixtureServer) -> FileExplorerModel {
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    return FileExplorerModel(hosts: { _ in client }, key: SessionKey(host: ServerChoice.thisMacID, id: session))
}

/// Waits for `done` until `seconds` have gone by on the clock, not for a number of turns: a loaded machine stretches each turn, and what is waited for is an event, not a time.
@MainActor private func until(seconds: Double = 30, _ done: @MainActor () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + .seconds(seconds)
    while ContinuousClock.now < deadline {
        if done() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return done()
}

@Test func theNoticeOfTheFilesIsWhatTheGoldenFileSays() throws {
    let golden = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: fixtures).appendingPathComponent("chat-live-updates.json"))) as? [String: Any])
    let notice = try #require((golden["notices"] as? [[String: Any]])?.first { $0["topic"] as? String == "files" })
    #expect(HostNotice(line: try JSONSerialization.data(withJSONObject: notice)) == .files(sessionId: "c3d4e5f6-2a1b-4c8d-9e0f-1a2b3c4d5e03"))
    // a notice that names no session says nothing the app can use
    #expect(HostNotice(line: Data(#"{"event":"changed","topic":"files"}"#.utf8)) == nil)
    // the request the app sends is the one the golden file holds
    let request = try #require((golden["subscribeFiles"] as? [String: Any])?["request"] as? [String: Any])
    #expect(request["fileSessionIds"] as? [String] == ["c3d4e5f6-2a1b-4c8d-9e0f-1a2b3c4d5e03"])
}

@MainActor @Test func aNoticeReadsTheOpenFileAgainAndSaysItChangedUntilDismissedOrItsChangesAreSeen() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    await files.toggle("src")
    await files.open("README.md")
    let before = files.lines.count
    #expect(files.file?.rev == "r2" && files.showsFileChanged == false)
    let following = Task { await files.follow(retry: .milliseconds(20)) }
    defer { following.cancel() }
    // the panel is subscribed to the files of its session
    #expect(await until { server.live.listeners(ofFilesOf: tree).isEmpty == false })

    server.changeExplorerFile("README.md", text: "one\ntwo\nthree\n", rev: "r3", in: tree)
    #expect(await until { files.showsFileChanged })
    // what was open stays open, read again: the text is the new one, the tree and what is expanded are as they were
    #expect(files.openFile == "README.md" && files.lines.count == 3 && files.lines.count != before)
    #expect(files.expanded == ["src"] && files.content == .tree)

    // Dismiss: gone until the content changes once more
    files.dismissFileChanged()
    #expect(files.showsFileChanged == false)
    server.changeExplorerFile("README.md", text: "one\ntwo\n", rev: "r4", in: tree)
    #expect(await until { files.showsFileChanged })

    // View changes: the Changes tab, and nothing says it again while it is shown
    await files.viewFileChanges()
    #expect(files.shownTab == .changes && files.showsFileChanged == false)
    server.changeExplorerFile("README.md", text: "one\n", rev: "r5", in: tree)
    #expect(await until { files.file?.rev == "r5" })
    #expect(files.showsFileChanged == false)

    // what changed while the Changes tab showed it was seen there
    await files.selectTab(.file)
    #expect(files.showsFileChanged == false)
}

@MainActor @Test func aFileOfAFolderWhoseChangesAreNotTrackedChangesWithoutANoticeAndSoDoesAFileWithNoChangesTab() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(untracked, of: server)
    await files.load()
    await files.open("README.md")
    let following = Task { await files.follow(retry: .milliseconds(20)) }
    defer { following.cancel() }
    #expect(await until { server.live.listeners(ofFilesOf: untracked).isEmpty == false })
    server.changeExplorerFile("README.md", text: "one\n", rev: "r9", in: untracked)
    #expect(await until { files.file?.rev == "r9" })
    #expect(files.showsFileChanged == false)

    // a file with no Changes tab has nowhere to look at what changed
    let tracked = explorer(of: server)
    await tracked.load()
    await tracked.open("empty.txt")
    let reading = Task { await tracked.follow(retry: .milliseconds(20)) }
    defer { reading.cancel() }
    #expect(await until { server.live.listeners(ofFilesOf: tree).isEmpty == false })
    server.changeExplorerFile("empty.txt", text: "now it has text\n", rev: "e2", in: tree)
    #expect(await until { tracked.file?.rev == "e2" })
    #expect(tracked.showsFileChanged == false)
}

@MainActor @Test func followingKeepsWhatShowedAndLeavingThePanelEndsTheSubscription() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    await files.toggle("src")
    let rows = files.rows
    let following = Task { await files.follow(retry: .milliseconds(20)) }
    defer { following.cancel() }
    #expect(await until { server.live.listeners(ofFilesOf: tree).isEmpty == false })
    // subscribing reads again, as what changed while it was down was never said; what showed stays as it was
    try await Task.sleep(for: .milliseconds(100))
    #expect(files.rows == rows && files.expanded == ["src"] && files.problem == nil)
    following.cancel()
    #expect(await until { server.live.listeners(ofFilesOf: tree).isEmpty })
}

@MainActor @Test func theLinkNamesTheFilesOfASessionToTheHostAndOnlyThoseAndSubscribesAgainAfterAReconnect() async throws {
    let host = LiveHost()
    defer { host.stop() }
    let link = SessionsLink(address: .unix(path: host.path), pace: { 0.02 }, looking: { true }, safety: { _ in 60 }, log: { _ in })
    let client = SessionsClient(address: { .unix(path: host.path) }, links: { _ in link })
    // the host is subscribed once the stream is returned: closing the connection before that (the host has read the request, the app has not yet read the answer) fails the subscribe and `fileNotices` gives nil, as it does for a host that cannot be asked now
    let notices = try #require(await client.fileNotices("s1"))
    let reading = Task { for await _ in notices {} }
    defer { reading.cancel() }
    // the files of the session are named, and no session is named to be kept awake
    #expect(host.subscribeFileSets.last == ["s1"])
    #expect(host.subscribeSets.last?.ids == [])
    // the next request of the app finds the connection closed and opens one: the host is told again
    let told = host.subscribeFileSets.count
    host.closeConnections()
    var again = false
    let deadline = ContinuousClock.now + .seconds(30)
    while again == false, ContinuousClock.now < deadline {
        _ = try? await client.list(archived: false)
        again = host.subscribeFileSets.count > told && host.subscribeFileSets.last == ["s1"]
        if again == false { try await Task.sleep(for: .milliseconds(10)) }
    }
    #expect(again)
    // the last one to leave takes the files off the set
    reading.cancel()
    #expect(await until { host.subscribeFileSets.last == [] })
}
