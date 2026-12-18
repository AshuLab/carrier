import Foundation
import Testing
@testable import CarrierCore

// MARK: what lets `carrier --version` be remembered

private func scratchFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("stamp-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

@Test func theSameFileHasTheSameStampAndAnotherSizeChangesIt() throws {
    let folder = try scratchFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appendingPathComponent("carrier")
    try Data("one".utf8).write(to: file)
    let first = programStamp([file.path])
    #expect(first != nil && programStamp([file.path]) == first)
    try Data("longer".utf8).write(to: file)
    #expect(programStamp([file.path]) != first)
}

@Test func aPathThatDoesNotExistHasNoStamp() throws {
    let folder = try scratchFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appendingPathComponent("carrier")
    try Data("x".utf8).write(to: file)
    #expect(programStamp([file.path, folder.appendingPathComponent("missing").path]) == nil)
    #expect(programStamp([]) == nil)
}

private func scratchDefaults() -> (UserDefaults, () -> Void) {
    let name = "remembered-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    return (defaults, { defaults.removePersistentDomain(forName: name) })
}

@Test func aRunThatFailedOrHasNoStampKeepsNothing() async {
    let (defaults, clean) = scratchDefaults()
    defer { clean() }
    var runs = 0
    #expect(await rememberedVersion(stamp: { "a" }, defaults: defaults) { runs += 1; return nil } == nil)
    #expect(await rememberedVersion(stamp: { "a" }, defaults: defaults) { runs += 1; return "0.1.0" } == "0.1.0") // the failure was not kept: it runs again
    #expect(await rememberedVersion(stamp: { nil }, defaults: defaults) { runs += 1; return "9.9.9" } == "9.9.9" && runs == 3)
    #expect(await rememberedVersion(stamp: { "a" }, defaults: defaults) { runs += 1; return "x" } == "0.1.0" && runs == 3) // what no stamp ran left the kept one alone
}

