import Foundation
import Testing
@testable import CarrierCore

private final class RecordingOpener: TerminalOpener {
    var opened: [URL] = []
    var texts: [String] = []

    func open(_ script: URL) throws {
        opened.append(script)
        texts.append((try? String(contentsOf: script, encoding: .utf8)) ?? "")
    }
}

private func scratch() throws -> String {
    let made = (NSTemporaryDirectory() as NSString).appendingPathComponent("carrier-forge-\(UUID().uuidString)")
    try FileManager.default.createDirectory(atPath: made, withIntermediateDirectories: true)
    return realpath(made, nil).map { String(cString: $0) }!
}

/// Anything outside the list, as a registry, the config or the host could hand back, is refused and nothing is written or opened.
@Test(arguments: [
    "remove", "Add", "add ", " add", "", "add; touch PWNED", "add'; touch PWNED; '", "add\ntouch PWNED", "$(touch PWNED)", "`touch PWNED`",
    "add && touch PWNED", "add\0", "../add", "--help", "acme-author",
])
func aVerbOutsideTheListIsRefused(verb: String) {
    #expect(throws: ForgeCommandError.notInTheList) { try forgeCommand(verb) }
}

#if os(macOS) // spawns /bin/sh or /usr/bin/script: the phone has no `Process`
@Test func theScriptRunsExactlyAgentForgeAdd() throws {
    let directory = try scratch()
    defer { try? FileManager.default.removeItem(atPath: directory) }
    let bin = directory + "/bin"
    try FileManager.default.createDirectory(atPath: bin, withIntermediateDirectories: true)
    try "#!/bin/sh\nprintf '%s\\n' \"$0\" \"$@\" > \"$RAN\"\n".write(toFile: bin + "/agent-forge", atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: bin + "/agent-forge")
    let url = try createBotInTerminal(opener: RecordingOpener(), directory: directory)
    let ran = directory + "/ran.txt"
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = [url.path]
    process.environment = ["PATH": bin + ":/usr/bin:/bin", "RAN": ran]
    try process.run()
    process.waitUntilExit()
    #expect(process.terminationStatus == 0)
    #expect(FileManager.default.fileExists(atPath: url.path) == false)
    #expect(try String(contentsOfFile: ran, encoding: .utf8).split(separator: "\n").map(String.init) == [bin + "/agent-forge", "add"])
}
#endif

