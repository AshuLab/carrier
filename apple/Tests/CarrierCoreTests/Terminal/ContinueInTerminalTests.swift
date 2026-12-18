import Foundation
import Testing
@testable import CarrierCore

/// A scratch engine folder with a folder inside, a configuration folder, a folder outside it and fake harnesses.
private struct Scratch {
    let base: String
    let engine: String
    let inside: String
    let config: String
    let outside: String
    let bin: String

    init() throws {
        let made = (NSTemporaryDirectory() as NSString).appendingPathComponent("carrier-continue-\(UUID().uuidString)")
        try FileManager.default.createDirectory(atPath: made, withIntermediateDirectories: true)
        let resolved = realpath(made, nil).map { String(cString: $0) }!  // /var is a link to /private/var
        base = resolved
        engine = resolved + "/engine"
        inside = engine + "/clone"
        config = resolved + "/config"
        outside = resolved + "/outside"
        bin = resolved + "/bin"
        for folder in [inside, config, outside, bin] { try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true) }
        // Each fake harness writes what it was run with into the folder it ran in.
        for name in ["claude", "codex", "agy"] {
            let path = bin + "/" + name
            let body = "#!/bin/sh\nprintf '%s\\n' \"$PWD\" \"${CLAUDE_CONFIG_DIR-unset}\" \"${CODEX_HOME-unset}\" \"$0\" \"$@\" > ran.txt\n"
            try body.write(toFile: path, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
        }
    }

    func remove() { try? FileManager.default.removeItem(atPath: base) }

    func descriptor(_ harness: String = "claude", id: String = "91d4be02-6a35-4c1e-9b7f-3e5a7c9d1f20", cwd: String? = nil, config: String? = nil) -> ResumeDescriptor {
        ResumeDescriptor(harness: harness, sessionId: id, cwd: cwd ?? inside, configDir: config)
    }

    func rejection(_ descriptor: ResumeDescriptor) -> ResumeRejection? {
        if case .failure(let rejection) = validateResume(descriptor, engine: engine) { rejection } else { nil }
    }
}

private let id = "91d4be02-6a35-4c1e-9b7f-3e5a7c9d1f20"

// MARK: the validator

@Test(arguments: ["", "gemini", "Claude", "claude ", "claude; id", "sh", "../claude"])
func anUnknownHarnessIsRejected(harness: String) throws {
    let scratch = try Scratch()
    defer { scratch.remove() }
    #expect(scratch.rejection(scratch.descriptor(harness)) == .unknownHarness)
}

@Test(arguments: [
    "", "two words", "with space ", "it's", "say\"hi\"", "a\nb", "a\n", "$(id)", "`id`", "a;b", "a&b", "a|b", "a/b", "../x", "-n", "--help", "_x",
    "a\\b", "a$HOME", "caf\u{E9}", "a\0b", String(repeating: "a", count: 129),
])
func aSessionIdOutsideTheStrictPatternIsRejected(sessionId: String) throws {
    let scratch = try Scratch()
    defer { scratch.remove() }
    #expect(scratch.rejection(scratch.descriptor(id: sessionId)) == .badSessionId)
}

@Test func aPathWithDotDotIsRejectedEvenWhenItLandsInsideTheEngineFolder() throws {
    let scratch = try Scratch()
    defer { scratch.remove() }
    #expect(scratch.rejection(scratch.descriptor(cwd: scratch.inside + "/../clone")) == .badFolder)
    #expect(scratch.rejection(scratch.descriptor(cwd: scratch.engine + "/../outside")) == .badFolder)
    #expect(scratch.rejection(scratch.descriptor(cwd: scratch.inside, config: scratch.config + "/../config")) == .badConfigDir)
}

@Test func aSymlinkOutOfTheEngineFolderIsRejected() throws {
    let scratch = try Scratch()
    defer { scratch.remove() }
    try FileManager.default.createSymbolicLink(atPath: scratch.engine + "/escape", withDestinationPath: scratch.outside)
    #expect(scratch.rejection(scratch.descriptor(cwd: scratch.engine + "/escape")) == .folderOutsideEngine)
    // A symlink that stays inside is fine and is resolved.
    try FileManager.default.createSymbolicLink(atPath: scratch.engine + "/alias", withDestinationPath: scratch.inside)
    #expect(validateResume(scratch.descriptor(cwd: scratch.engine + "/alias"), engine: scratch.engine) == .success(ValidResume(harness: "claude", sessionId: id, cwd: scratch.inside)))
}

@Test func aFolderThatDoesNotExistOrIsAFileIsRejected() throws {
    let scratch = try Scratch()
    defer { scratch.remove() }
    #expect(scratch.rejection(scratch.descriptor(cwd: scratch.engine + "/missing")) == .badFolder)
    try "x".write(toFile: scratch.engine + "/file", atomically: true, encoding: .utf8)
    #expect(scratch.rejection(scratch.descriptor(cwd: scratch.engine + "/file")) == .badFolder)
    #expect(scratch.rejection(scratch.descriptor(cwd: scratch.inside + "\0")) == .badFolder)
}

// MARK: the command and embedded launch

#if os(macOS) // spawns /bin/sh or /usr/bin/script: the phone has no `Process`
/// Runs a shell command inside a fresh PTY so interactive `-il` zsh shells never block on job control or inherit ambient dotfiles.
private func runInPty(
    _ command: String,
    scratch: Scratch,
    home: String,
    cwd: String? = nil,
    extraEnv: [String: String] = [:]
) throws -> (status: Int32, output: String) {
    let stdinPipe = Pipe()
    let stdoutPipe = Pipe()
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/script")
    process.arguments = ["-q", "/dev/null", "/bin/sh", "-c", command]
    if let cwd {
        process.currentDirectoryURL = URL(fileURLWithPath: cwd, isDirectory: true)
    }
    var env = [
        "HOME": home,
        "PATH": scratch.bin + ":/usr/bin:/bin",
    ]
    for (key, value) in extraEnv { env[key] = value }
    process.environment = env
    process.standardInput = stdinPipe
    process.standardOutput = stdoutPipe
    process.standardError = stdoutPipe
    try process.run()
    if let newline = "\n".data(using: .utf8) {
        try? stdinPipe.fileHandleForWriting.write(contentsOf: newline)
    }
    try? stdinPipe.fileHandleForWriting.close()
    process.waitUntilExit()
    let output = String(decoding: stdoutPipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    return (process.terminationStatus, output)
}

/// Runs the shell command with the fake harnesses; returns what the fake wrote in the folder it ran in.
private func run(_ command: String, scratch: Scratch, in folder: String) throws -> [String] {
    let home = scratch.base + "/run-home"
    try FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
    let result = try runInPty(command, scratch: scratch, home: home)
    #expect(result.status == 0)
    let ran = try String(contentsOfFile: folder + "/ran.txt", encoding: .utf8)
    return ran.split(separator: "\n", omittingEmptySubsequences: false).dropLast().map(String.init)
}

@Test(arguments: [
    "sp ace",
    "q'uote and \"double\"",
    "$(touch PWNED) `touch PWNED` ${HOME}",
    "semi; touch PWNED; && touch PWNED || | & > < ( ) # ! * ? ~",
    "back\\slash",
    "-n --help",
    "Jos\u{E9} \u{2603} \u{65E5}\u{672C}\u{8A9E}",
])
func aHostileFolderNameStaysInert(name: String) throws {
    let scratch = try Scratch()
    defer { scratch.remove() }
    let folder = scratch.engine + "/" + name
    let config = scratch.base + "/" + name
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(atPath: config, withIntermediateDirectories: true)
    for harness in ["claude", "codex", "agy"] {
        let valid = try #require(try? validateResume(scratch.descriptor(harness, cwd: folder, config: config), engine: scratch.engine).get())
        let ran = try run(resumeCommand(valid), scratch: scratch, in: folder)
        let expected: [String] = switch harness {
        case "claude": [folder, config, "unset", scratch.bin + "/claude", "--resume", id]
        case "codex": [folder, "unset", config, scratch.bin + "/codex", "resume", id]
        default: [folder, "unset", "unset", scratch.bin + "/agy", "--conversation", id]
        }
        #expect(ran == expected)

        try? FileManager.default.removeItem(atPath: folder + "/ran.txt")
        let embeddedRan = try run(embeddedResumeLaunch(valid).command, scratch: scratch, in: folder)
        #expect(embeddedRan == expected)
    }
    // Nothing inside the names was executed anywhere under the scratch folder.
    let found = FileManager.default.enumerator(atPath: scratch.base)?.allObjects.compactMap { $0 as? String }.filter { $0.hasSuffix("PWNED") }
    #expect(found?.isEmpty == true)
}
#endif

// MARK: the shared script opener

private final class RecordingOpener: TerminalOpener {
    var opened: [URL] = []
    var fails = false
    var seenMode: Int?
    var seenText: String?

    func open(_ script: URL) throws {
        if fails { throw ContinueError.notWritten }
        opened.append(script)
        seenMode = (try? FileManager.default.attributesOfItem(atPath: script.path)[.posixPermissions] as? Int) ?? nil
        seenText = try? String(contentsOf: script, encoding: .utf8)
    }
}

@Test func aScriptThatCannotBeOpenedIsDeleted() throws {
    let scratch = try Scratch()
    defer { scratch.remove() }
    let opener = RecordingOpener()
    opener.fails = true
    #expect(throws: ContinueError.notWritten) {
        try openScript({ _ in "#!/bin/sh\n" }, opener: opener, directory: scratch.base)
    }
    #expect(try FileManager.default.contentsOfDirectory(atPath: scratch.base).filter { $0.hasSuffix(".command") }.isEmpty)
}

@Test func aFolderForTheScriptThatDoesNotExistIsAnError() throws {
    let scratch = try Scratch()
    defer { scratch.remove() }
    #expect(throws: ContinueError.notWritten) {
        try openScript({ _ in "#!/bin/sh\n" }, opener: RecordingOpener(), directory: scratch.base + "/missing")
    }
}

// MARK: the model

#if os(macOS) // spawns /bin/sh or /usr/bin/script: the phone has no `Process`
@Test func embeddedResumeLaunchExecutesFakeHarnessesAndFailsClosedWhenFolderDisappears() throws {
    let scratch = try Scratch()
    defer { scratch.remove() }

    let emptyHome = scratch.base + "/fake-home"
    try FileManager.default.createDirectory(atPath: emptyHome, withIntermediateDirectories: true)
    // User dotfiles that export conflicting CLAUDE_CONFIG_DIR / CODEX_HOME must not override the inline command prefix.
    try """
    export CLAUDE_CONFIG_DIR="/wrong/claude"
    export CODEX_HOME="/wrong/codex"
    """.write(toFile: emptyHome + "/.zshenv", atomically: true, encoding: .utf8)

    func runEmbedded(_ launch: EmbeddedResumeLaunch, cwd: String) throws -> (status: Int32, output: String) {
        try runInPty(
            launch.command,
            scratch: scratch,
            home: emptyHome,
            cwd: cwd,
            extraEnv: [
                "CLAUDE_CONFIG_DIR": "/wrong/env/claude",
                "CODEX_HOME": "/wrong/env/codex",
            ]
        )
    }

    for harness in ["claude", "codex", "agy"] {
        try? FileManager.default.removeItem(atPath: scratch.inside + "/ran.txt")
        let valid = try validateResume(scratch.descriptor(harness, config: scratch.config), engine: scratch.engine).get()
        let launch = embeddedResumeLaunch(valid)
        let result = try runEmbedded(launch, cwd: scratch.inside)
        #expect(result.status == 0)

        let ran = try String(contentsOfFile: scratch.inside + "/ran.txt", encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .dropLast()
            .map(String.init)
        let expected: [String] = switch harness {
        case "claude": [scratch.inside, scratch.config, "/wrong/codex", scratch.bin + "/claude", "--resume", id]
        case "codex": [scratch.inside, "/wrong/claude", scratch.config, scratch.bin + "/codex", "resume", id]
        default: [scratch.inside, "/wrong/claude", "/wrong/codex", scratch.bin + "/agy", "--conversation", id]
        }
        #expect(ran == expected)
    }

    // If the validated folder vanishes before execution, cd fails closed with non-zero exit and never runs in $HOME.
    let vanishingFolder = scratch.engine + "/vanishing"
    try FileManager.default.createDirectory(atPath: vanishingFolder, withIntermediateDirectories: true)
    let valid = try validateResume(scratch.descriptor("claude", cwd: vanishingFolder, config: scratch.config), engine: scratch.engine).get()
    let launch = embeddedResumeLaunch(valid, bundle: english.bundle, locale: english.locale)
    try FileManager.default.removeItem(atPath: vanishingFolder)

    let failed = try runEmbedded(launch, cwd: emptyHome)
    #expect(failed.status != 0)
    #expect(failed.output.contains("Continue in Terminal exited with status"))
    #expect(FileManager.default.fileExists(atPath: emptyHome + "/ran.txt") == false)
}
#endif
