import Foundation
import Testing
@testable import CarrierCore

@Test func aPathIsFoundWhereTheSessionWorksOrFromTheHomeOrAsGiven() {
    let there: (String) -> Bool = { ["/work/src/a.ts", "/Users/me/notes.md", "/tmp/x/"].contains($0) || $0 == "/tmp/x" }
    #expect(resolvedFile("src/a.ts", in: "/work", home: "/Users/me", exists: there)?.path == "/work/src/a.ts")
    #expect(resolvedFile("src/a.ts:42:7", in: "/work", home: "/Users/me", exists: there)?.path == "/work/src/a.ts")
    #expect(resolvedFile("~/notes.md", in: nil, home: "/Users/me", exists: there)?.path == "/Users/me/notes.md")
    #expect(resolvedFile("/tmp/x/", in: nil, home: "/Users/me", exists: there)?.path == "/tmp/x")
    #expect(resolvedFile("./src/../src/a.ts", in: "/work", home: "/Users/me", exists: there)?.path == "/work/src/a.ts")
}

@Test func aNameWithNoFileBehindItIsNoLink() {
    let none: (String) -> Bool = { _ in false }
    #expect(resolvedFile("/tmp/missing.txt", in: "/work", exists: none) == nil)
    #expect(resolvedFile("src/a.ts", in: nil, exists: { _ in true }) == nil)
    #expect(resolvedFile("", in: "/work", exists: { _ in true }) == nil)
}

@Test func aClickShowsTheFileAndCommandOpensOnlyWhatCannotRun() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("file-links-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    func make(_ name: String, executable: Bool = false) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try "x".write(to: url, atomically: true, encoding: .utf8)
        if executable { try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path) }
        return url
    }
    let note = try make("note.md"), script = try make("run.sh"), tool = try make("tool.txt", executable: true), command = try make("x.command")
    let bundle = folder.appendingPathComponent("Some.app")
    try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: true)
    #expect(fileClick(note, command: false) == .reveal && fileClick(note, command: true) == .open)
    #expect(fileClick(folder, command: false) == .reveal && fileClick(folder, command: true) == .open)
    // what could run is only ever shown
    #expect(fileClick(script, command: true) == .reveal && fileClick(tool, command: true) == .reveal && fileClick(command, command: true) == .reveal)
    #expect(fileClick(bundle, command: true) == .reveal)
}

@Test func aFileOfASessionOfAnotherHostIsNeverLookedForOnThisMacsDisk() {
    #expect(resolvedFile("/tmp/x", in: "/work", host: "2F4C1A9E-0000-4000-8000-000000000001", exists: { _ in true }) == nil)
    #expect(resolvedFile("~/notes.md", in: nil, host: "2F4C1A9E-0000-4000-8000-000000000001", exists: { _ in true }) == nil)
    #expect(resolvedFile("/tmp/x", in: "/work", host: ServerChoice.thisMacID, exists: { _ in true }) != nil)
}
