import Foundation
import Testing
@testable import CarrierCore

// What the projects model and the sheet read from the host instead of this Mac's disk (docs/specs/sessions-service.md: `hostInfo`, `listProjects`, `listDirectory`).

private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T { try JSONDecoder().decode(type, from: Data(json.utf8)) }

@MainActor @Test func aProjectsFileThatDoesNotMatchGivesItsProblemAndNoRows() async throws {
    let folder = NSTemporaryDirectory() + "carrier-host-read-\(UUID().uuidString)"
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(atPath: folder) }
    try Data(#"{"projects":[{"path":"/a","origin":"added"}]}"#.utf8).write(to: ProjectsFile(folder: folder).url)
    let model = projectsModel(CloneHost(writing: folder), repo: { _ in nil })
    await model.refresh()
    #expect(model.rows.count == 1 && model.problems.isEmpty)
    try Data(#"{"projects":[{"path":"/a","origin":"wrong"}]}"#.utf8).write(to: ProjectsFile(folder: folder).url)
    await model.refresh()
    #expect(model.rows.isEmpty && model.problems.count == 1 && model.hostProblem == nil)
}

@Test func aRemoteHostIsAskedLessOftenThanOneOnThisMac() {
    #expect(ProjectsModel.interval(local: .seconds(1), hostIsLocal: true) == .seconds(1))
    #expect(ProjectsModel.interval(local: .seconds(1), hostIsLocal: false) == .seconds(15))
    // a pace slower than the floor is kept
    #expect(ProjectsModel.interval(local: .seconds(30), hostIsLocal: false) == .seconds(30))
}

@MainActor @Test func eachModelKnowsWhetherItsHostIsThisMacAndARemoteHostsRowKeepsTheImageItsHostKeeps() async throws {
    let folder = NSTemporaryDirectory() + "carrier-host-read-\(UUID().uuidString)"
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(atPath: folder) }
    try Data(#"{"projects":[{"path":"/a","origin":"added","icon":{"image":"x.png"}}]}"#.utf8).write(to: ProjectsFile(folder: folder).url)
    let remote = projectsModel(CloneHost(writing: folder), repo: { _ in nil }, local: false)
    let here = projectsModel(CloneHost(writing: folder), repo: { _ in nil }, local: true)
    await remote.refresh()
    await here.refresh()
    // the host keeps the picture, so the row names it whichever host it is: the tile asks that host for it
    #expect(remote.rows.count == 1 && remote.hostIsHere == false && here.hostIsHere)
    #expect(remote.rows[0].tile.image == ProjectIconImageRef(path: "/a", name: "x.png") && here.rows[0].tile.image == remote.rows[0].tile.image)
    #expect(remote.hostName == "Mac" && here.hostName == "Mac")
}
