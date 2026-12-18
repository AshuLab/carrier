import Foundation
import Testing
@testable import CarrierCore

// What the shared sheet needs without a model: a pasted address and the projects folder.

@Test func theProjectsFolderIsChatJsonsOrUnderTheCarrierFolder() {
    let home = "/Users/x"
    func folder(_ json: String?) -> String { projectsFolder(sessionsJSON: json.map { Data($0.utf8) }, carrierFolder: "/Users/x/.carrier", home: home) }
    #expect(folder(nil) == "/Users/x/.carrier/projects")
    #expect(folder("nope") == "/Users/x/.carrier/projects")
    #expect(folder("{\"agents\":{}}") == "/Users/x/.carrier/projects")
    #expect(folder("{\"projectsFolder\":\"~/Projects/carrier\"}") == "/Users/x/Projects/carrier")
    #expect(folder("{\"projectsFolder\":\"/srv/p\"}") == "/srv/p")
    #expect(folder("{\"projectsFolder\":\"\"}") == "/Users/x/.carrier/projects")
}

private struct ProjectFolderFixture: Decodable {
    let carrier: String
    let layout: Layout
    let cases: [Case]

    struct Layout: Decodable {
        let dirs: [String]
        let files: [String: String]
        let symlinks: [String: String]
        let unreadable: [String]
    }

    struct Case: Decodable {
        let name: String
        let path: String
        let carrier: String?
        let relative: Bool?
        let refusal: String?
    }
}

@Test func projectFolderRefusalMatchesTheSharedContractTable() throws {
    let fixtureURL = testPaths().fixtures.appendingPathComponent("project-folder.json")
    let fixture = try JSONDecoder().decode(ProjectFolderFixture.self, from: Data(contentsOf: fixtureURL))
    let root = NSTemporaryDirectory() + "pf-\(UUID().uuidString)"
    let fm = FileManager.default
    try fm.createDirectory(atPath: root, withIntermediateDirectories: true)
    defer {
        for dir in fixture.layout.unreadable { _ = chmod(root + "/" + dir, 0o755) }
        try? fm.removeItem(atPath: root)
    }
    for dir in fixture.layout.dirs {
        try fm.createDirectory(atPath: root + "/" + dir, withIntermediateDirectories: true)
    }
    for (file, body) in fixture.layout.files {
        let path = root + "/" + file
        try fm.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try Data(body.utf8).write(to: URL(fileURLWithPath: path))
    }
    for (link, target) in fixture.layout.symlinks {
        try fm.createSymbolicLink(atPath: root + "/" + link, withDestinationPath: root + "/" + target)
    }
    for dir in fixture.layout.unreadable {
        #expect(chmod(root + "/" + dir, 0o000) == 0)
    }
    for entry in fixture.cases {
        let carrier = root + "/" + (entry.carrier ?? fixture.carrier)
        let target = entry.relative == true ? entry.path : root + "/" + entry.path
        #expect(projectFolderRefusal(target, carrierFolder: carrier)?.text == entry.refusal, Comment(rawValue: entry.name))
    }
}

private struct WorktreeClashFixture: Decodable {
    struct Other: Decodable {
        let path: String
        let name: String?
        let repo: String?
    }

    struct Case: Decodable {
        let name: String
        let folder: String
        let repo: String?
        let others: [Other]
        let refusal: String?
    }

    let cases: [Case]
}

@Test func worktreeClashRefusalMatchesTheSharedTableTheHostChecksToo() throws {
    let url = testPaths().fixtures.appendingPathComponent("worktree-clash.json")
    let fixture = try JSONDecoder().decode(WorktreeClashFixture.self, from: Data(contentsOf: url))
    for entry in fixture.cases {
        let others = entry.others.map { ProjectRow(path: $0.path, name: $0.name ?? projectFolderName($0.path), repo: $0.repo) }
        #expect(worktreeClashRefusal(folder: entry.folder, repo: entry.repo, among: others, home: "/Users/ana")?.text == entry.refusal, Comment(rawValue: entry.name))
    }
}

private struct SameRepositoryFixture: Decodable {
    let one: [String]
    let different: [String]
    let notAddresses: [String]
}

// The twin of the host's `sameRepository` test in src/sessions/folder.test.ts: both run the one table, so a change to one fails until the other agrees.
@Test func sameRepositoryMatchesTheSharedTableTheHostChecksToo() throws {
    let url = testPaths().fixtures.appendingPathComponent("same-repository.json")
    let table = try JSONDecoder().decode(SameRepositoryFixture.self, from: Data(contentsOf: url))
    #expect(table.one.count >= 4)
    for a in table.one { for b in table.one { #expect(sameRepository(a, b), Comment(rawValue: "\(a) \(b)")) } }
    for other in table.different { for one in table.one { #expect(sameRepository(other, one) == false, Comment(rawValue: "\(other) \(one)")) } }
    for value in table.notAddresses { for other in table.one + [value] { #expect(sameRepository(value, other) == false, Comment(rawValue: "\(value) \(other)")) } }
}
