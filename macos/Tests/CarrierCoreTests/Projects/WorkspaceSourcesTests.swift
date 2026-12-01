import Foundation
import Testing
@testable import CarrierCore

// What the shared sheet needs without a model: a pasted address and the projects folder.

@Test func theUrlStepAcceptsOneRepositoryInTheFormsTheSpecListsAndNothingElse() {
    for text in [
        "AshuLab/carrier", "  AshuLab/carrier  ", "AshuLab/carrier.git", "https://github.com/AshuLab/carrier",
        "https://github.com/AshuLab/carrier.git", "https://github.com/AshuLab/carrier/", "github.com/AshuLab/carrier",
    ] {
        #expect(repoReference(text) == "AshuLab/carrier", "\(text)")
    }
    for text in [
        "", "AshuLab", "a/b/c", "../x", "AshuLab/..", "https://github.com/AshuLab/carrier/tree/main", "https://gitlab.com/a/b", "git@github.com:a/b.git",
        "./x", "AshuLab/.", "AshuLab/", "/carrier", "AshuLab carrier/x", "Ashu Lab/carrier", "http://github.com/a/b", "https://github.com/a",
    ] {
        #expect(repoReference(text) == nil, "\(text)")
    }
}

@Test func theProjectsFolderIsChatJsonsOrUnderTheCarrierFolder() {
    let home = "/Users/x"
    func folder(_ json: String?) -> String { projectsFolder(chatJSON: json.map { Data($0.utf8) }, carrierFolder: "/Users/x/.carrier", home: home) }
    #expect(folder(nil) == "/Users/x/.carrier/chat/projects")
    #expect(folder("nope") == "/Users/x/.carrier/chat/projects")
    #expect(folder("{\"agents\":{}}") == "/Users/x/.carrier/chat/projects")
    #expect(folder("{\"projectsFolder\":\"~/Projects/carrier\"}") == "/Users/x/Projects/carrier")
    #expect(folder("{\"projectsFolder\":\"/srv/p\"}") == "/srv/p")
    #expect(folder("{\"projectsFolder\":\"\"}") == "/Users/x/.carrier/chat/projects")
}

@Test func aProjectNameIsOnePlainFolderNameOfAtMostAHundredCharacters() {
    for name in ["a", "my-app", "my_app.2", "A1", "_x", "a.", String(repeating: "a", count: 100)] { #expect(projectNameProblem(name) == nil, "\(name)") }
    for name in ["", ".", "..", ".hidden", "-x", "a/b", "../x", "a b", "a\n", "é", "ñandú", String(repeating: "a", count: 101)] { #expect(projectNameProblem(name) != nil, "\(name)") }
}

@Test func theProjectsFolderMayNotBeTheEngineOrTheChatsStateLogsOrWorktreesOrInsideThem() throws {
    func problem(_ folder: String) -> String? { projectsFolderRefusal(folder, carrierFolder: "/data/carrier")?.text }
    for name in ["engine", "chat/state", "chat/logs", "chat/worktrees"] {
        #expect(problem("/data/carrier/\(name)")?.contains("Carrier's own \(name) folder") == true)
        #expect(problem("/data/carrier/\(name)/a/b") != nil)
    }
    for ok in ["/data/carrier", "/data/carrier/chat", "/data/carrier/chat/projects", "/data/carrier/engines", "/data/other/engine", "/Users/x/Projects"] { #expect(problem(ok) == nil, "\(ok)") }
    #expect(problem("projects") == "The projects folder must be an absolute path")
    // a symlink into the engine's folder is refused too
    let base = NSTemporaryDirectory() + "link-\(UUID().uuidString)"
    defer { try? FileManager.default.removeItem(atPath: base) }
    try FileManager.default.createDirectory(atPath: base + "/carrier/engine/worktrees", withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(atPath: base + "/alias", withDestinationPath: base + "/carrier/engine/worktrees")
    #expect(projectsFolderRefusal(base + "/alias", carrierFolder: base + "/carrier") != nil)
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
        #expect(worktreeClashRefusal(folder: entry.folder, repo: entry.repo, among: others)?.text == entry.refusal, Comment(rawValue: entry.name))
    }
}

private struct SameRepositoryFixture: Decodable {
    let one: [String]
    let different: [String]
    let notAddresses: [String]
}

// The twin of the host's `sameRepository` test in src/chat/folder.test.ts: both run the one table, so a change to one fails until the other agrees.
@Test func sameRepositoryMatchesTheSharedTableTheHostChecksToo() throws {
    let url = testPaths().fixtures.appendingPathComponent("same-repository.json")
    let table = try JSONDecoder().decode(SameRepositoryFixture.self, from: Data(contentsOf: url))
    #expect(table.one.count >= 4)
    for a in table.one { for b in table.one { #expect(sameRepository(a, b), Comment(rawValue: "\(a) \(b)")) } }
    for other in table.different { for one in table.one { #expect(sameRepository(other, one) == false, Comment(rawValue: "\(other) \(one)")) } }
    for value in table.notAddresses { for other in table.one + [value] { #expect(sameRepository(value, other) == false, Comment(rawValue: "\(value) \(other)")) } }
}
