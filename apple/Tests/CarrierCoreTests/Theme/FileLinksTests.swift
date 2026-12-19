import Foundation
import Testing
@testable import CarrierCore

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
