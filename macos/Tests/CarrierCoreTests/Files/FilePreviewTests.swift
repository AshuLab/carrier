import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import CarrierCore

// What the preview draws beyond text (docs/macos/files.md): Markdown, images, a folder's entries and the breadcrumbs, against the fixture host (chat-explorer.json) and as pure functions.

private let session = "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"

@MainActor private func explorer(of server: FixtureServer) -> FileExplorerModel {
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    return FileExplorerModel(hosts: { _ in client }, key: SessionKey(host: ServerChoice.thisMacID, id: session))
}

@Test func onlyMarkdownFilesAreMarkdown() {
    for path in ["README.md", "docs/Guide.MD", "a.markdown", "notes/b.mdown"] { #expect(isMarkdownFile(path), "\(path)") }
    for path in ["md", "a.mdx.ts", "readme", "docs/md/a.txt"] { #expect(isMarkdownFile(path) == false, "\(path)") }
}

@MainActor @Test func aMarkdownFileIsReadAsTextAndItsSourceIsShownOnlyWhenAsked() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    await files.open("docs/ui.md")
    #expect(files.file?.state == .text && files.lines.isEmpty == false && files.showsSource == false)
    files.showsSource = true
    // read again, it stays as it was; another file starts drawn
    await files.load()
    #expect(files.showsSource)
    await files.open("README.md")
    #expect(files.showsSource == false)
}

@Test func aPictureIsMeasuredFromItsBytesAndWhatIsNotOneIsNot() throws {
    let data = try Data(contentsOf: testPaths().fixtures.appendingPathComponent("chat-explorer.json"))
    let golden = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let files = try #require(golden["files"] as? [String: [String: Any]])
    func reply(_ path: String) throws -> SessionFile { try JSONDecoder().decode(SessionFile.self, from: JSONSerialization.data(withJSONObject: try #require(files[path]))) }
    let logo = try #require(fileImage(try reply("docs/logo.png")))
    #expect(logo.width == 96 && logo.height == 64 && logo.bytes == logo.data.count)
    #expect(fileImage(try reply("docs/broken.png")) == nil)
    #expect(fileImage(SessionFile(state: .image, mime: "image/png", data: "not base64 !")) == nil)
    #expect(fileImage(SessionFile(state: .text, text: "x")) == nil)
}

@Test func aPictureWithMorePixelsThanItsBytesSuggestIsNotDrawn() throws {
    // a few kilobytes of PNG that say 8,001 by 5,001: decoding it would take about as much memory as the pixels, whatever the file weighs
    let (width, height) = (8_001, 5_001)
    #expect(width * height > maxImagePixels)
    let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
    let out = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(out, "public.png" as CFString, 1, nil))
    CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
    #expect(CGImageDestinationFinalize(destination))
    #expect(out.length < 5 * 1024 * 1024)
    #expect(fileImage(SessionFile(state: .image, mime: "image/png", data: (out as Data).base64EncodedString())) == nil)
}

@MainActor @Test func anImageIsDrawnWithItsMeasuresAndBytesThatAreNotOneAreABinary() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    await files.open("docs/logo.png")
    #expect(files.file?.state == .image && files.lines.isEmpty && files.fileProblem == nil)
    #expect(files.image.map { [$0.width, $0.height] } == [96, 64])
    // the bytes are kept once
    #expect(files.file?.data == nil)
    // read again, the same picture stays
    await files.load()
    #expect(files.image?.width == 96)

    await files.open("docs/broken.png")
    #expect(files.file?.state == .binary && files.image == nil)
    // it is offered as any binary is
    #expect(files.waysOut.finder != nil)

    await files.open("wallpaper.png")
    #expect(files.file?.state == .tooLarge && files.image == nil)
}

@MainActor @Test func pickingAFolderShowsItsEntriesAndOpensItInTheTree() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    #expect(files.folderPreview == nil)

    await files.pick(try #require(files.rows.first { $0.path == "docs" }))
    #expect(files.openFile == "docs" && files.previewsFolder && files.selected == "docs" && files.expanded == ["docs"])
    guard case .listing(let listing) = files.folderPreview else { throw FixtureError.unreadable("\(String(describing: files.folderPreview))") }
    #expect(listing.entries.map(\.name) == ["guides", "broken.png", "logo.png", "ui.md"])
    #expect(files.file == nil)

    // an entry of the list: a folder opens in the tree, a file in the preview
    await files.open(try #require(listing.entries.first), in: "docs")
    #expect(files.openFile == "docs/guides" && files.previewsFolder && files.expanded == ["docs", "docs/guides"])
    await files.open(SessionEntry(name: "logo.png", kind: .file), in: "docs")
    #expect(files.openFile == "docs/logo.png" && files.previewsFolder == false && files.selected == "docs/logo.png" && files.image != nil && files.folderPreview == nil)

    // picking a closed folder again closes it in the tree and keeps listing it
    await files.pick(try #require(files.rows.first { $0.path == "docs" }))
    #expect(files.expanded == ["docs/guides"])
    guard case .listing = files.folderPreview else { throw FixtureError.unreadable("a closed folder is still listed") }
}

@MainActor @Test func aCrumbTakesThePersonToAFolderOfTheTreeWithTheFoldersAboveIt() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    await files.open("docs/guides/getting-started/index.md")
    #expect(files.file?.state == .text)

    await files.goToFolder("docs/guides")
    #expect(files.openFile == "docs/guides" && files.previewsFolder && files.selected == "docs/guides")
    #expect(files.expanded == ["docs", "docs/guides"])
    #expect(files.rows.contains { $0.path == "docs/guides/getting-started" })
    guard case .listing(let listing) = files.folderPreview else { throw FixtureError.unreadable("\(String(describing: files.folderPreview))") }
    #expect(listing.entries.map(\.name) == ["getting-started"])

    // the first crumb is the session's folder
    await files.goToFolder("")
    #expect(files.openFile == "" && files.selected == nil)
    guard case .listing(let root) = files.folderPreview else { throw FixtureError.unreadable("\(String(describing: files.folderPreview))") }
    #expect(root.entries.contains { $0.name == "docs" })
}

@MainActor @Test func aFolderThatIsEmptyGoneOrUnreadableIsToldApartInThePreview() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()

    await files.pick(try #require(files.rows.first { $0.path == "empty" }))
    guard case .listing(let empty) = files.folderPreview else { throw FixtureError.unreadable("\(String(describing: files.folderPreview))") }
    #expect(empty.entries.isEmpty)

    // gone: the preview says so, and the tree has it closed
    await files.pick(try #require(files.rows.first { $0.path == "moved" }))
    #expect(files.folderPreview == .missing && files.problem == nil && files.expanded.contains("moved") == false)

    // refused or failed: the preview closes and the panel says why over the tree
    await files.pick(try #require(files.rows.first { $0.path == "locked" }))
    #expect(files.openFile == nil && files.folderPreview == nil)
    guard case .failed = files.problem else { throw FixtureError.unreadable("\(String(describing: files.problem))") }
    await files.pick(try #require(files.rows.first { $0.path == "shared" }))
    #expect(files.openFile == nil)
    guard case .refused = files.problem else { throw FixtureError.unreadable("\(String(describing: files.problem))") }

    // a large one is cut
    await files.pick(try #require(files.rows.first { $0.path == "large" }))
    guard case .listing(let large) = files.folderPreview else { throw FixtureError.unreadable("\(String(describing: files.folderPreview))") }
    #expect(large.truncated)
}

@MainActor @Test func aFolderThatTheHostCannotAnswerKeepsItsPreviewUnderItsProblem() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    var down = false
    let files = FileExplorerModel(hosts: { _ in down ? nil : client }, key: SessionKey(host: ServerChoice.thisMacID, id: session))
    await files.load()
    await files.goToFolder("docs")
    server.stop()
    down = true
    await files.load()
    guard case .listing = files.folderPreview else { throw FixtureError.unreadable("what was read stays") }
    #expect(files.problem == .hostDown)
    files.closeFile()
    #expect(files.openFile == nil && files.previewsFolder == false)
}

@Test func theCrumbsOfAPathStartAtTheSessionsFolder() {
    #expect(breadcrumbs(path: "", root: "carrier") == [Crumb(path: "", title: "carrier")])
    #expect(breadcrumbs(path: "src/sessions/explorer.ts", root: "carrier").map { [$0.path, $0.title] } == [["", "carrier"], ["src", "src"], ["src/sessions", "sessions"], ["src/sessions/explorer.ts", "explorer.ts"]])
}

@Test func theCrumbsThatDoNotFitKeepTheFirstAndTheLastBehindAMenu() {
    let crumbs = breadcrumbs(path: "a/b/c/d/e", root: "root")
    let all = collapseCrumbs(crumbs, visible: 6)
    #expect(all.head == crumbs && all.hidden.isEmpty && all.tail.isEmpty)
    let five = collapseCrumbs(crumbs, visible: 5)
    #expect(five.head.map(\.title) == ["root"] && five.hidden.map(\.title) == ["a", "b"] && five.tail.map(\.title) == ["c", "d", "e"])
    let three = collapseCrumbs(crumbs, visible: 3)
    #expect(three.head.map(\.title) == ["root"] && three.hidden.map(\.title) == ["a", "b", "c", "d"] && three.tail.map(\.title) == ["e"])
    // never fewer than the first, the menu and the open item
    #expect(collapseCrumbs(crumbs, visible: 1) == three)
    #expect(collapseCrumbs(Array(crumbs.prefix(2)), visible: 3).hidden.isEmpty)
}
