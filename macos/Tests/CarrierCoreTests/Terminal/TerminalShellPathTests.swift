import Foundation
import Testing

@testable import CarrierCore

// The Shell row of Settings › Terminal: what it stores for what was typed, and the program a new pane runs. No disk: `isProgram` is given.

private let programs: Set<String> = ["/bin/zsh", "/opt/homebrew/bin/fish", "/usr/local/bin/my shell"]
private func isProgram(_ path: String) -> Bool { programs.contains(path) }

@Suite struct TerminalShellPathTests {
    @Test func nothingTypedIsTheLoginShell() {
        #expect(TerminalSettings.checkShellPath("", isProgram: isProgram) == .success(nil))
        #expect(TerminalSettings.checkShellPath("  \n ", isProgram: isProgram) == .success(nil))
    }

    @Test func anAbsolutePathToAProgramIsStoredTrimmed() {
        #expect(TerminalSettings.checkShellPath("/bin/zsh", isProgram: isProgram) == .success("/bin/zsh"))
        #expect(TerminalSettings.checkShellPath("  /opt/homebrew/bin/fish ", isProgram: isProgram) == .success("/opt/homebrew/bin/fish"))
        #expect(TerminalSettings.checkShellPath("/usr/local/bin/my shell", isProgram: isProgram) == .success("/usr/local/bin/my shell"))
    }

    @Test func aPathThatIsNotAbsoluteIsRefused() {
        for typed in ["zsh", "fish", "./zsh", "~/bin/zsh", "Default", "bin/zsh"] {
            #expect(TerminalSettings.checkShellPath(typed, isProgram: isProgram) == .failure(.notAbsolute), "\(typed)")
        }
    }

    @Test func anAbsolutePathThatIsNotAProgramIsRefused() {
        #expect(TerminalSettings.checkShellPath("/bin/nope", isProgram: isProgram) == .failure(.notExecutable))
        #expect(TerminalSettings.checkShellPath("/", isProgram: isProgram) == .failure(.notExecutable))
    }

    @Test func theDiskSaysWhatIsAProgram() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("shell-path-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let program = folder.appendingPathComponent("run")
        let text = folder.appendingPathComponent("notes.txt")
        try "#!/bin/sh\n".write(to: program, atomically: true, encoding: .utf8)
        try "hello".write(to: text, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: text.path)

        #expect(TerminalSettings.isProgramOnDisk(program.path))
        #expect(TerminalSettings.isProgramOnDisk(text.path) == false)
        #expect(TerminalSettings.isProgramOnDisk(folder.path) == false)
        #expect(TerminalSettings.isProgramOnDisk(folder.appendingPathComponent("missing").path) == false)
        #expect(TerminalSettings.checkShellPath(program.path) == .success(program.path))
        #expect(TerminalSettings.checkShellPath(text.path) == .failure(.notExecutable))
    }

    @Test func aNewPaneRunsTheShellSettingsNamesElseTheLoginShellElseZsh() {
        let named = TerminalSettings(shellPath: "/opt/homebrew/bin/fish")
        #expect(named.shellProgram(environment: ["SHELL": "/bin/bash"], isProgram: isProgram) == "/opt/homebrew/bin/fish")
        #expect(TerminalSettings().shellProgram(environment: ["SHELL": "/bin/bash"], isProgram: isProgram) == "/bin/bash")
        #expect(TerminalSettings().shellProgram(environment: ["SHELL": "zsh"], isProgram: isProgram) == "/bin/zsh")
        #expect(TerminalSettings().shellProgram(environment: [:], isProgram: isProgram) == "/bin/zsh")
        // a program that was removed since it was chosen does not leave every new pane ending at once with 127
        let gone = TerminalSettings(shellPath: "/opt/homebrew/bin/gone")
        #expect(gone.shellProgram(environment: ["SHELL": "/bin/bash"], isProgram: isProgram) == "/bin/bash")
    }

    @Test func theRefusalsAreSaidInEnglishAndSpanish() {
        #expect(TerminalShellPathRefusal.notAbsolute.message(bundle: english.bundle, locale: english.locale) == "Use the full path of a program, starting with /")
        #expect(TerminalShellPathRefusal.notExecutable.message(bundle: english.bundle, locale: english.locale) == "There is no program to run at that path")
        #expect(TerminalShellPathRefusal.notAbsolute.message(bundle: spanish.bundle, locale: spanish.locale) == "Usa la ruta completa de un programa, que empiece por /")
        #expect(TerminalShellPathRefusal.notExecutable.message(bundle: spanish.bundle, locale: spanish.locale) == "No hay ningún programa que ejecutar en esa ruta")
    }
}
