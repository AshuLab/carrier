import Foundation
import Testing
@testable import CarrierCore

// A click on a link in the conversation, in the explorer's model against the fixture host (docs/specs/file-explorer.md, stories 12 and 13).

private let fixtures = testPaths().fixtures.path
private let tree = "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"

@MainActor private func explorer(of server: FixtureServer) -> FileExplorerModel {
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    return FileExplorerModel(hosts: { _ in client }, key: SessionKey(host: ServerChoice.thisMacID, id: tree))
}

@MainActor @Test func aLinkOpensThePanelExpandsTheTreeToTheFileAndShowsItAtItsLine() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    #expect(files.isOpen == false)
    await files.load()
    await files.reveal("src/login/index.ts", line: 9)
    #expect(files.isOpen && files.openFile == "src/login/index.ts" && files.selected == "src/login/index.ts")
    #expect(files.expanded == ["src", "src/login"])
    #expect(files.rows.map(\.path).contains("src/login/index.ts") && files.file?.state == .text)
    #expect(files.focus?.line == 9)
    // the same file asked for another line is shown at it, and asked for with none, at no line
    let first = files.focus
    await files.reveal("src/login/index.ts", line: 9)
    #expect(files.focus?.line == 9 && files.focus != first)
    await files.reveal("src/login/index.ts")
    #expect(files.focus == nil && files.openFile == "src/login/index.ts")
    // another file starts over
    await files.reveal("README.md", line: 2)
    #expect(files.openFile == "README.md" && files.focus?.line == 2 && files.expanded == ["src", "src/login"])
}

@MainActor @Test func aLinkWorksWithThePanelClosedAndTheTreeNotYetRead() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.reveal("src/sessions/server.ts")
    #expect(files.isOpen && files.openFile == "src/sessions/server.ts" && files.expanded == ["src", "src/sessions"])
    #expect(files.rows.contains { $0.path == "src/sessions/server.ts" })
}

@MainActor @Test func aLinkToAFolderExpandsItInTheTreeAndOpensNoFile() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    await files.reveal("src/sessions", folder: true)
    #expect(files.expanded == ["src", "src/sessions"] && files.selected == "src/sessions" && files.openFile == nil)
    #expect(files.rows.contains { $0.path == "src/sessions/server.ts" })
    // the session's own folder is the root, which is always open
    await files.reveal("", folder: true)
    #expect(files.isOpen && files.openFile == nil)
}

@MainActor @Test func aLinkIntoAGeneratedFolderBringsOnlyItsBranchIntoTheTree() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    #expect(files.rows.contains { $0.name == "node_modules" } == false)
    await files.reveal("node_modules/left-pad/index.js")
    #expect(files.openFile == "node_modules/left-pad/index.js" && files.file?.state == .text)
    #expect(files.rows.map(\.path).contains("node_modules/left-pad/index.js"))
    // the other generated folder stays out, and the switch is still off
    #expect(files.rows.contains { $0.name == "dist" } == false && files.showGenerated == false)
    // a folder that is read again keeps the branch
    await files.load()
    #expect(files.rows.map(\.path).contains("node_modules/left-pad/index.js"))
    // among the folders, in the host's order
    let top = files.rows.filter { $0.depth == 0 }.map(\.name)
    #expect(top.firstIndex(of: "node_modules")! > top.firstIndex(of: "moved")! && top.firstIndex(of: "node_modules")! < top.firstIndex(of: "shared")!)
}

@MainActor @Test func theChangedFilterIsLeftSoTheLinkShowsInTheTree() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    files.changedOnly = true
    await files.reveal("README.md")
    #expect(files.changedOnly == false && files.rows.contains { $0.path == "README.md" })
}

@MainActor @Test func aLinkToAFileThatIsGoneSaysSoInThePreviewEvenWhenItsFolderIsGoneToo() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    await files.reveal("gone.md")
    #expect(files.openFile == "gone.md" && files.file?.state == .missing && files.selected == "gone.md")
    // the folder is gone: it is not left open, nothing new is chosen, and the file is asked for all the same
    await files.reveal("moved/inside.md")
    #expect(files.expanded.contains("moved") == false && files.selected == "gone.md" && files.openFile == "moved/inside.md")
}
