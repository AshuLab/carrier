import Foundation
import Testing
@testable import CarrierCore

// The app's reading of projects.json (docs/adr/0041): a file that does not match is reported with the field. The writing is the host's (src/sessions/project-edits.ts); the model's
// requests are checked here against the fixture host's code.

private func temporaryFolder() throws -> String {
    let folder = NSTemporaryDirectory() + "carrier-projects-\(UUID().uuidString)"
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    return folder
}

private let twoProjects = #"""
{"projects":[
 {"path":"/a","origin":"cloned","name":"A","icon":{"color":"teal","image":"a.png"},"defaults":{"workIn":"worktree"},"actions":[{"name":"Install","command":"pnpm i","when":"newWorktree","onFail":"stop"}]},
 {"path":"~/b","origin":"added","tags":["x","y"],"hidden":true}
]}
"""#

@MainActor @Test func theStartOfAProjectIsWrittenWithItsAgentAndTakenOutWithoutOne() async throws {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    try Data(twoProjects.utf8).write(to: URL(fileURLWithPath: folder + "/projects.json"))
    let model = projectsModel(CloneHost(writing: folder), repo: { _ in nil })
    await model.refresh()
    let start = NewSessionStart(agent: "claude", model: "haiku", effort: "high", access: ["permissionMode": "acceptEdits"])
    #expect(await model.setStart(start, path: "/a"))
    #expect(model.rows[0].defaults == ProjectDefaults(agent: "claude", model: "haiku", effort: "high", access: ["permissionMode": "acceptEdits"], workIn: .newWorktree))
    // another provider's values are not kept; with no agent nothing of the start is, and workIn stays
    #expect(await model.setStart(NewSessionStart(agent: "", model: "haiku", effort: "high"), path: "/a"))
    #expect(model.rows[0].defaults == ProjectDefaults(workIn: .newWorktree))
}
