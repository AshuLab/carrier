import Foundation
import Testing

@testable import CarrierCore

// The rows of Settings › Terminal › New terminals and the opacity: what each stores for what was typed, and what a new pane gets from them. No pane: the parsers and merges are pure.

@Suite struct TerminalShellSettingsTests {
    private func scratch() -> (AppPreferences, () -> Void) {
        let suite = "carrier.terminal.shell.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return (AppPreferences(defaults: defaults), { defaults.removePersistentDomain(forName: suite) })
    }

    private func environment(_ text: String) -> [String: String]? {
        if case .success(let variables) = TerminalShellEnvironment.parse(text) { variables } else { nil }
    }

    private func refusal(_ text: String) -> TerminalShellRefusal? {
        if case .failure(let why) = TerminalShellEnvironment.parse(text) { why } else { nil }
    }

    // MARK: start folder

    @Test func aStartFolderIsAFolderThatExistsOnTheDisk() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("start-folder-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("notes.txt")
        try "hello".write(to: file, atomically: true, encoding: .utf8)

        #expect(TerminalSettings.checkStartFolder(folder.path) == .success(folder.path))
        #expect(TerminalSettings.checkStartFolder("  \(folder.path) \n") == .success(folder.path), "stored trimmed")
        #expect(TerminalSettings.checkStartFolder(file.path) == .failure(.notAFolder), "a file is not a folder")
        #expect(TerminalSettings.checkStartFolder(folder.appendingPathComponent("missing").path) == .failure(.notAFolder))
        #expect(TerminalSettings.checkStartFolder("relative/folder") == .failure(.notAFolder))
    }

    @Test func nothingTypedIsTheHomeFolderAndATildeIsExpanded() {
        #expect(TerminalSettings.checkStartFolder("") == .success(nil))
        #expect(TerminalSettings.checkStartFolder(" \n ") == .success(nil))
        #expect(TerminalSettings.checkStartFolder("~/Projects", isFolder: { $0 == NSHomeDirectory() + "/Projects" }) == .success(NSHomeDirectory() + "/Projects"))
        #expect(TerminalSettings.checkStartFolder("~/Projects", isFolder: { _ in false }) == .failure(.notAFolder))
    }

    @Test func aNewTerminalStartsInTheStartFolderWhileItExistsElseInTheHomeFolder() {
        let named = TerminalSettings(shell: TerminalShellSettings(startFolder: "/work/api"))
        #expect(named.startFolder(home: "/Users/me", isFolder: { $0 == "/work/api" }) == "/work/api")
        #expect(named.startFolder(home: "/Users/me", isFolder: { _ in false }) == "/Users/me", "a folder that is gone since it was chosen")
        #expect(TerminalSettings().startFolder(home: "/Users/me", isFolder: { _ in true }) == "/Users/me")
    }

    // MARK: environment

    @Test func eachLineIsANameAndItsValueAndTheLastOfARepeatedNameWins() {
        #expect(environment("") == [:])
        #expect(environment("  \n\n \t \n") == [:], "blank lines are nothing")
        #expect(environment("FOO=bar") == ["FOO": "bar"])
        #expect(environment("FOO=1\nBAR=2\nFOO=3") == ["FOO": "3", "BAR": "2"])
        #expect(environment("  FOO=bar  \r\nBAZ=x") == ["FOO": "bar", "BAZ": "x"], "each line is trimmed, a Windows line break too")
        #expect(environment("EMPTY=") == ["EMPTY": ""])
        #expect(environment("URL=https://x.test/?a=b&c=d") == ["URL": "https://x.test/?a=b&c=d"], "the value is all that follows the first =")
        #expect(environment("QUOTED=\"a b\"") == ["QUOTED": "\"a b\""], "quotes are part of the value, as typed")
        #expect(environment("_a1=ok\nA_B_2=ok") == ["_a1": "ok", "A_B_2": "ok"])
    }

    @Test func aLineThatIsNotANameEqualsAValueIsRefusedWithItsNumber() {
        #expect(refusal("FOO") == .notAssignment(line: 1))
        #expect(refusal("FOO=1\n\nbar") == .notAssignment(line: 3), "the number is the one the person sees, blank lines counted")
        #expect(refusal("=value") == .notAssignment(line: 1))
        #expect(refusal("1A=x") == .notAssignment(line: 1), "a name does not start with a digit")
        #expect(refusal("A B=x") == .notAssignment(line: 1))
        #expect(refusal("A-B=x") == .notAssignment(line: 1))
        #expect(refusal("FOO =bar") == .notAssignment(line: 1))
        #expect(refusal("# FOO=bar") == .notAssignment(line: 1), "there are no comments")
        #expect(refusal("export FOO=bar") == .notAssignment(line: 1))
        #expect(refusal("ÑAME=x") == .notAssignment(line: 1), "a name is ASCII")
        #expect(refusal("OK=1\nBAD") == .notAssignment(line: 2), "one bad line refuses the whole text")
    }

    @Test func theTextToStoreHasItsLinesTrimmedAndNoBlankOnes() {
        #expect(TerminalShellEnvironment.normalized("  A=1 \n\n\tB=2\n") == "A=1\nB=2")
        #expect(TerminalShellEnvironment.normalized(" \n ") == "")
        #expect(TerminalShellEnvironment.normalized("A=1\nA=2") == "A=1\nA=2", "a repeated name is kept: the person sees what they typed")
    }

    @Test func whatIsStoredIsReadLeniently() {
        // the preference edited by hand: the lines that are not valid are left out and the rest is used
        #expect(TerminalShellEnvironment.variables(in: "A=1\nnope\nB=2\nA=3") == ["A": "3", "B": "2"])
        #expect(TerminalShellEnvironment.removed(in: "A\n# no\nB*\nA") == ["A", "B*"])
        #expect(TerminalShellEnvironment.variables(in: "") == [:] && TerminalShellEnvironment.removed(in: "").isEmpty)
    }

    // MARK: removed variables

    @Test func removedVariablesAreNamesOrPrefixesEachOnce() {
        #expect(TerminalShellEnvironment.parseRemoved("") == .success([]))
        #expect(TerminalShellEnvironment.parseRemoved("FOO\n\n  BAR_*  \nFOO\nFOO") == .success(["FOO", "BAR_*"]))
        #expect(TerminalShellEnvironment.parseRemoved("AWS_*") == .success(["AWS_*"]))
        for bad in ["*", "A B", "A=1", "1A", "A*B", "A**", "-x", "# c"] {
            #expect(TerminalShellEnvironment.parseRemoved("OK\n\(bad)") == .failure(.notAName(line: 2)), "\(bad)")
        }
    }

    // MARK: merges

    @Test func theAppsOwnVariablesWinOverThePersonsAndTheRestOfBothStay() {
        let person = ["CLAUDE_CONFIG_DIR": "/theirs", "FOO": "bar", "TERM_X": "1"]
        let app = ["CLAUDE_CONFIG_DIR": "/accounts/work", "CODEX_HOME": "/accounts/codex"]
        #expect(TerminalShellEnvironment.merged(person: person, app: app) == [
            "CLAUDE_CONFIG_DIR": "/accounts/work", "CODEX_HOME": "/accounts/codex", "FOO": "bar", "TERM_X": "1",
        ])
        #expect(TerminalShellEnvironment.merged(person: [:], app: app) == app)
        #expect(TerminalShellEnvironment.merged(person: person, app: [:]) == person)
    }

    @Test func theRemovedVariablesAreAddedToTheAppsAndNeverReplaceThem() {
        let app = ["CLAUDECODE", "CLAUDE_*"]
        #expect(TerminalShellEnvironment.unset(app: app, person: ["AWS_*", "NODE_ENV"]) == ["CLAUDECODE", "CLAUDE_*", "AWS_*", "NODE_ENV"])
        #expect(TerminalShellEnvironment.unset(app: app, person: ["CLAUDECODE", "X"]) == ["CLAUDECODE", "CLAUDE_*", "X"], "the app's own is not listed twice")
        #expect(TerminalShellEnvironment.unset(app: app, person: []) == app)
    }

    // MARK: stored

    @Test func theRowsAreStoredAndResetTakesThemOut() {
        let (prefs, cleanup) = scratch()
        defer { cleanup() }
        #expect(prefs.terminal.shell == TerminalShellSettings() && prefs.terminal.opacity == nil)
        #expect(prefs.terminal.shell.integration && prefs.terminal.shell.startFolder == nil)

        var terminal = prefs.terminal
        terminal.shell = TerminalShellSettings(startFolder: "/tmp", environment: "A=1\nB=2", unsetEnvironment: "AWS_*", integration: false)
        terminal.opacity = 0.35
        prefs.terminal = terminal
        #expect(prefs.terminal.shell == terminal.shell && prefs.terminal.opacity == 0.35)
        #expect(prefs.value(Preference.terminalShellEnvironment) == "A=1\nB=2")

        // an empty text stores nothing, so it is told apart from nothing by nobody
        terminal.shell.environment = ""
        terminal.shell.unsetEnvironment = ""
        prefs.terminal = terminal
        #expect(prefs.value(Preference.terminalShellEnvironment) == nil && prefs.value(Preference.terminalShellUnsetEnvironment) == nil)

        prefs.reset(.terminal)
        #expect(prefs.terminal.shell == TerminalShellSettings() && prefs.terminal.opacity == nil)
        #expect(prefs.value(Preference.terminalOpacity) == nil && prefs.value(Preference.terminalShellStartFolder) == nil)
    }

    // MARK: opacity

    @Test func theOpacityIsStoredInsideTheRangeAndNothingFollowsTranslucentWindows() {
        let (prefs, cleanup) = scratch()
        defer { cleanup() }
        for (given, kept) in [(0.0, 0.0), (0.5, 0.5), (1.0, 1.0), (-3.0, 0.0), (7.0, 1.0), (Double.nan, 0.0)] {
            var terminal = prefs.terminal
            terminal.opacity = given
            prefs.terminal = terminal
            #expect(prefs.terminal.opacity == kept, "\(given)")
        }
        var terminal = prefs.terminal
        terminal.opacity = nil
        prefs.terminal = terminal
        #expect(prefs.value(Preference.terminalOpacity) == nil)
        #expect(TerminalSettings(opacity: 9).opacity == 1)
    }

    @Test func untilItIsSetTheOpacityFollowsTranslucentWindowsAndOnceSetItIsUsedAsIs() {
        func opacity(_ settings: TerminalSettings, translucent: Bool) -> Double {
            TerminalAppearanceProfile(theme: .carrier, translucent: translucent, terminalSettings: settings).backgroundOpacity
        }
        #expect(opacity(TerminalSettings(), translucent: true) == 0, "glass with Translucent windows on")
        #expect(opacity(TerminalSettings(), translucent: false) == 1, "solid with it off")
        #expect(opacity(TerminalSettings(opacity: 0.4), translucent: true) == 0.4, "the person's, on glass")
        #expect(opacity(TerminalSettings(opacity: 0.4), translucent: false) == 0.4)
        #expect(opacity(TerminalSettings(opacity: 1), translucent: true) == 1, "a set 1 is solid even on glass")
        #expect(opacity(TerminalSettings(opacity: 0), translucent: false) == 0, "a set 0 is clear even with it off")
    }

    // MARK: words

    @Test func theRefusalsAreSaidInEnglishAndSpanish() {
        let en = (english.bundle, english.locale)
        let es = (spanish.bundle, spanish.locale)
        #expect(TerminalShellRefusal.notAFolder.message(bundle: en.0, locale: en.1) == "There is no folder at that path")
        #expect(TerminalShellRefusal.notAFolder.message(bundle: es.0, locale: es.1) == "No hay ninguna carpeta en esa ruta")
        #expect(TerminalShellRefusal.notAssignment(line: 3).message(bundle: en.0, locale: en.1).hasPrefix("Line 3 is not NAME=value"))
        #expect(TerminalShellRefusal.notAssignment(line: 3).message(bundle: es.0, locale: es.1).hasPrefix("La línea 3 no es NOMBRE=valor"))
        #expect(TerminalShellRefusal.notAName(line: 2).message(bundle: en.0, locale: en.1) == "Line 2 is not a variable name or a prefix ending in *, such as CLAUDE_*")
        #expect(TerminalShellRefusal.notAName(line: 2).message(bundle: es.0, locale: es.1) == "La línea 2 no es un nombre de variable ni un prefijo que termine en *, como CLAUDE_*")
    }
}
