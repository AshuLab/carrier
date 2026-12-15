import Foundation
import Testing

@testable import CarrierCore

// The rows of Settings › Terminal › Shell and new terminals (When a terminal opens) and the opacity: what each stores for what was typed, and what a new pane gets from them. No pane: the parsers and merges are pure.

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

    @Test func nothingTypedIsTheHomeFolderAndATildeIsExpanded() {
        #expect(TerminalSettings.checkStartFolder("") == .success(nil))
        #expect(TerminalSettings.checkStartFolder(" \n ") == .success(nil))
        #expect(TerminalSettings.checkStartFolder("~/Projects", isFolder: { $0 == NSHomeDirectory() + "/Projects" }) == .success(NSHomeDirectory() + "/Projects"))
        #expect(TerminalSettings.checkStartFolder("~/Projects", isFolder: { _ in false }) == .failure(.notAFolder))
    }

    @Test func aStoredStartFolderFollowsTheSameRulesAsTheOneTyped() {
        // hand-edited values: a relative path, a path with spaces around it, a leading ~
        func start(_ stored: String?, isFolder: @escaping (String) -> Bool = { _ in true }) -> String {
            TerminalSettings(shell: TerminalShellSettings(startFolder: stored)).startFolder(home: "/Users/me", isFolder: isFolder)
        }
        #expect(start("relative/folder") == "/Users/me", "a relative path is ignored even when it would exist")
        #expect(start("") == "/Users/me")
        #expect(start("  /work/api \n") == "/work/api")
        #expect(start("~/Projects", isFolder: { $0 == NSHomeDirectory() + "/Projects" }) == NSHomeDirectory() + "/Projects")
        #expect(start("/work/api", isFolder: { _ in false }) == "/Users/me")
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

    @Test func theTextToStoreHasItsLinesTrimmedAndNoBlankOnes() {
        #expect(TerminalShellEnvironment.normalized("  A=1 \n\n\tB=2\n") == "A=1\nB=2")
        #expect(TerminalShellEnvironment.normalized(" \n ") == "")
        #expect(TerminalShellEnvironment.normalized("A=1\nA=2") == "A=1\nA=2", "a repeated name is kept: the person sees what they typed")
    }

    // MARK: managed variables

    @Test func theNamesCarrierManagesAreRefusedInBothParsersWithTheirLine() {
        let names = ["TERM", "COLORTERM", "TERM_PROGRAM", "LANG", "ZDOTDIR", "XDG_DATA_DIRS", "CARRIER_TERM_TOKEN", "CARRIER_TERM_USER_ZDOTDIR", "CARRIER_TERM_FISH_DIR", "CARRIER_TERM_"]
        for name in names {
            #expect(refusal("OK=1\n\(name)=x") == .managed(line: 2, name: name), "\(name)")
            #expect(TerminalShellEnvironment.parseRemoved("OK\n\(name)") == .failure(.managed(line: 2, name: name)), "\(name)")
            #expect(TerminalShellEnvironment.isManaged(name))
        }
        // near names are the person's own
        for name in ["TERMINAL", "TERM2", "MY_TERM", "LANGUAGE", "LC_ALL", "COLORS", "CARRIER_TERMINAL", "CARRIER_TERM", "CLAUDE_CONFIG_DIR", "CODEX_HOME", "term"] {
            #expect(environment("\(name)=x") == [name: "x"], "\(name)")
            #expect(TerminalShellEnvironment.parseRemoved(name) == .success([name]), "\(name)")
        }
    }

    @Test func aManagedNameInAStoredTextIsDroppedAndTheRestIsUsed() {
        #expect(TerminalShellEnvironment.variables(in: "A=1\nTERM=dumb\nLANG=C\nZDOTDIR=/x\nXDG_DATA_DIRS=/y\nCARRIER_TERM_TOKEN=t\nCOLORTERM=no\nTERM_PROGRAM=x\nB=2") == ["A": "1", "B": "2"])
        #expect(TerminalShellEnvironment.removed(in: "A\nTERM\nTERM*\nCARRIER_TERM_*\nCARRIER_*\nLANG\nB*\nTERMINAL*") == ["A", "B*", "TERMINAL*"])
        #expect(TerminalShellEnvironment.merged(person: ["TERM": "dumb", "CARRIER_TERM_TOKEN": "t", "FOO": "bar"], app: [:]) == ["FOO": "bar"])
        #expect(TerminalShellEnvironment.unset(app: ["CLAUDECODE"], person: ["TERM", "CARRIER_TERM_*", "X"]) == ["CLAUDECODE", "X"])
    }

    @Test func aControlCharacterInAValueIsRefusedAndDroppedButATabIsKept() {
        for bad in ["a\u{0}b", "a\u{1}b", "a\u{1B}[0m", "a\u{7F}", "\u{0}", "a\u{9F}b"] {
            #expect(refusal("OK=1\nFOO=\(bad)") == .controlCharacter(line: 2), "\(bad.unicodeScalars.map(\.value))")
            #expect(TerminalShellEnvironment.variables(in: "FOO=\(bad)\nOK=1") == ["OK": "1"])
        }
        #expect(environment("FOO=a\tb") == ["FOO": "a\tb"], "a tab is text")
        #expect(refusal("FOO\u{0}=x") == .notAssignment(line: 1), "a name has no control characters")
        #expect(TerminalShellEnvironment.parseRemoved("FOO\u{0}") == .failure(.notAName(line: 1)))
        #expect(TerminalShellEnvironment.removed(in: "FOO\u{0}\nBAR") == ["BAR"])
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

    // MARK: words

    @Test func theRefusalsAreSaidInEnglishAndSpanish() {
        let en = (english.bundle, english.locale)
        let es = (spanish.bundle, spanish.locale)
        #expect(TerminalShellRefusal.notAFolder.message(bundle: en.0, locale: en.1) == "There is no folder at that path")
        #expect(TerminalShellRefusal.notAFolder.message(bundle: es.0, locale: es.1) == "No hay ninguna carpeta en esa ruta")
        #expect(TerminalShellRefusal.notAssignment(line: 3).message(bundle: en.0, locale: en.1).hasPrefix("Write line 3 as NAME=value"))
        #expect(TerminalShellRefusal.notAssignment(line: 3).message(bundle: es.0, locale: es.1).hasPrefix("Escribe la línea 3 como NOMBRE=valor"))
        #expect(TerminalShellRefusal.notAName(line: 2).message(bundle: en.0, locale: en.1) == "Line 2 must be one variable name, or a prefix ending in * such as CLAUDE_*")
        #expect(TerminalShellRefusal.notAName(line: 2).message(bundle: es.0, locale: es.1) == "La línea 2 debe ser un solo nombre de variable, o un prefijo que termine en * como CLAUDE_*")
        let managed = TerminalShellRefusal.managed(line: 4, name: "TERM*")
        #expect(managed.message(bundle: en.0, locale: en.1).hasPrefix("Remove line 4: Carrier sets TERM* itself"))
        #expect(managed.message(bundle: es.0, locale: es.1).hasPrefix("Quita la línea 4: Carrier define TERM* por su cuenta"))
        for name in TerminalShellEnvironment.managed {
            #expect(managed.message(bundle: en.0, locale: en.1).contains(name) && managed.message(bundle: es.0, locale: es.1).contains(name), "the message lists \(name)")
        }
        #expect(TerminalShellRefusal.controlCharacter(line: 5).message(bundle: en.0, locale: en.1).hasPrefix("Line 5 has a hidden control character"))
        #expect(TerminalShellRefusal.controlCharacter(line: 5).message(bundle: es.0, locale: es.1).hasPrefix("La línea 5 tiene un carácter de control"))
    }
}
