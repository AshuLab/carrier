import Foundation
import Testing
@testable import CarrierCore

// What the projects model and the sheet read from the host instead of this Mac's disk (docs/specs/sessions-service.md: `hostInfo`, `listProjects`, `listDirectory`).

private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T { try JSONDecoder().decode(type, from: Data(json.utf8)) }

@Test func theRepliesOfTheHostsReadsDecode() throws {
    let info = try decode(HostInfo.self, #"{"home":"/Users/x","projectsFolder":"/Users/x/.carrier/projects","carrierFolder":"/Users/x/.carrier","hostname":"mac"}"#)
    #expect(info == HostInfo(home: "/Users/x", projectsFolder: "/Users/x/.carrier/projects", carrierFolder: "/Users/x/.carrier", hostname: "mac"))

    let listing = try decode(DirectoryListing.self, """
    {"path":"/Users/x/code","parent":"/Users/x","truncated":false,"entries":[
      {"name":".hidden","path":"/Users/x/code/.hidden","git":false,"hidden":true},
      {"name":"app","path":"/Users/x/code/app","git":true,"hidden":false}]}
    """)
    #expect(listing.parent == "/Users/x" && listing.truncated == false)
    #expect(listing.entries.map(\.name) == [".hidden", "app"] && listing.entries.map(\.hidden) == [true, false] && listing.entries.map(\.git) == [false, true])
    #expect(try decode(DirectoryListing.self, #"{"path":"/","parent":null,"truncated":true,"entries":[]}"#).parent == nil)

    let projects = try decode(ProjectsListReply.self, """
    {"projects":[
      {"path":"~/code/app","name":"App","origin":"cloned","pinned":true,"hidden":false,"tags":["a"],"status":"ok","isGit":true,"repo":"acme/app"},
      {"path":"/gone","origin":"added","status":"notFound","isGit":false,"repo":null}]}
    """).projects
    #expect(projects.map(\.found) == [true, false] && projects.map(\.isGit) == [true, false] && projects.map(\.repo) == ["acme/app", nil])
    // the computed keys are the host's reading, not part of the entry
    #expect(projects[0].entry.json["status"] == nil && projects[0].entry.json["repo"] == nil && projects[0].entry.json["path"] as? String == "~/code/app")
}

@MainActor @Test func theRowsComeFromTheHostWithWhatItReadFromEachFolder() async throws {
    let folder = NSTemporaryDirectory() + "carrier-host-read-\(UUID().uuidString)"
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(atPath: folder) }
    try Data(#"{"projects":[{"path":"/Users/x/gone","origin":"added"},{"path":"/Users/x/plain","origin":"added"}]}"#.utf8).write(to: ProjectsFile(folder: folder).url)
    let host = CloneHost(writing: folder)
    let model = projectsModel(host, repo: { _ in nil })
    #expect(model.rows.isEmpty && model.home == "" && model.projectsPath == "" && model.carrierFolder == "")
    // until the host has been asked once, a page shows its projects as being read
    #expect(model.loaded == false)
    await model.refresh()
    #expect(model.loaded)
    #expect(model.rows.map(\.path) == ["/Users/x/gone", "/Users/x/plain"])
    // a folder the host does not have is not found; a repository with no GitHub origin has none
    #expect(model.rows.map(\.status) == [.notFound, .notFound] && model.rows.map(\.repo) == [nil, nil])
    // where the host is comes from the host
    #expect(model.home == "/Users/x" && model.carrierFolder == folder && model.projectsPath.isEmpty == false && model.hostProblem == nil)
}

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

@MainActor @Test func anOlderHostIsToldToRestartAndAHostThatDoesNotAnswerLeavesTheRowsAsTheyWere() async throws {
    // an older host does not have the reads: refused as every request it lacks is
    let older = CloneHost()
    let model = projectsModel(older, repo: { _ in nil })
    await model.refresh()
    // a host that could not give its projects has still said something: it is loaded, with its problem
    #expect(model.loaded)
    #expect(model.rows.isEmpty && model.hostProblem == Refusal.projectsNeedNewerHost.shown(bundle: english.bundle, locale: english.locale))

    // one that answered and then stops answering keeps what it said, and says why
    let folder = NSTemporaryDirectory() + "carrier-host-read-\(UUID().uuidString)"
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(atPath: folder) }
    try Data(#"{"projects":[{"path":"/a","origin":"added"}]}"#.utf8).write(to: ProjectsFile(folder: folder).url)
    let host = CloneHost(writing: folder)
    let kept = projectsModel(host, repo: { _ in nil })
    await kept.refresh()
    host.listFailure = ControlError.timeout
    await kept.refresh()
    #expect(kept.rows.map(\.path) == ["/a"] && kept.hostProblem == Refusal.hostNotAnswering.shown(bundle: english.bundle, locale: english.locale))
    host.listFailure = nil
    await kept.refresh()
    #expect(kept.hostProblem == nil)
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
