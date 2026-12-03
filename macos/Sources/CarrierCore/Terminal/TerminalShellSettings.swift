import Foundation

/// Why Settings › Terminal › Shell and new terminals does not take what was typed.
public enum TerminalShellRefusal: Error, Equatable, Sendable {
    case notAFolder
    /// A line of the environment (numbered from 1 as the person typed it) that is not `NAME=value`.
    case notAssignment(line: Int)
    /// A line of the removed variables that is not a name or a `PREFIX*`.
    case notAName(line: Int)
    /// A line that sets or removes a variable Carrier manages itself (`TerminalShellEnvironment.managed`).
    case managed(line: Int, name: String)
    /// A line whose value holds a control character other than a tab.
    case controlCharacter(line: Int)

    public func message(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .notAFolder: Copy.terminalShellNotAFolder(bundle: bundle, locale: locale)
        case .notAssignment(let line): Copy.terminalShellNotAssignment(line: line, bundle: bundle, locale: locale)
        case .notAName(let line): Copy.terminalShellNotAName(line: line, bundle: bundle, locale: locale)
        case .managed(let line, let name):
            Copy.terminalShellManaged(line: line, name: name, managed: TerminalShellEnvironment.managed.joined(separator: ", "), bundle: bundle, locale: locale)
        case .controlCharacter(let line): Copy.terminalShellControlCharacter(line: line, bundle: bundle, locale: locale)
        }
    }
}

/// The rows of Settings › Terminal › Shell and new terminals (When a terminal opens), as the preferences keep them.
/// The variables are the text the person typed (one per line, kept as `normalized` has it), so the row shows what it stores.
public struct TerminalShellSettings: Equatable, Codable, Sendable {
    /// The folder a new terminal starts in when it has none to inherit; `nil` is the home folder.
    public var startFolder: String?
    /// `NAME=value`, one per line, added to the environment of a new pane before the app's own variables.
    public var environment: String
    /// A name or a `PREFIX*`, one per line, taken out of the environment of a new pane besides the ones the app removes.
    public var unsetEnvironment: String
    /// Whether a new pane of the person's shell gets the hooks that give it blocks and the native command line.
    public var integration: Bool

    public init(startFolder: String? = nil, environment: String = "", unsetEnvironment: String = "", integration: Bool = true) {
        self.startFolder = startFolder
        self.environment = environment
        self.unsetEnvironment = unsetEnvironment
        self.integration = integration
    }
}

extension TerminalSettings {
    /// What the Start folder row stores for what was typed: `nil` for nothing (the home folder), the path of a folder that exists (a leading `~` expanded), or why not.
    public static func checkStartFolder(_ typed: String, isFolder: (String) -> Bool = isAccessibleTerminalDirectory) -> Result<String?, TerminalShellRefusal> {
        let path = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if path.isEmpty { return .success(nil) }
        guard let folder = existingFolder(path, isFolder: isFolder) else { return .failure(.notAFolder) }
        return .success(folder)
    }

    /// The path with a leading `~` expanded when it is absolute and a folder, else `nil`: the one rule of what is typed and of what is stored.
    private static func existingFolder(_ path: String, isFolder: (String) -> Bool) -> String? {
        let expanded = (path as NSString).expandingTildeInPath
        return expanded.hasPrefix("/") && isFolder(expanded) ? expanded : nil
    }

    /// Where a new terminal with no folder to inherit starts: the one Settings names while it is still a folder, else the home folder.
    public func startFolder(home: String = NSHomeDirectory(), isFolder: (String) -> Bool = isAccessibleTerminalDirectory) -> String {
        shell.startFolder.flatMap { Self.existingFolder($0.trimmingCharacters(in: .whitespacesAndNewlines), isFolder: isFolder) } ?? home
    }
}

/// The parsers and merges of the environment rows: pure, so the rules are tested without a pane.
public enum TerminalShellEnvironment {
    /// The variables Carrier manages itself: the terminal's identity and locale (set by the package before the person's text applies) and the ones the shell hooks read.
    /// The person's text can neither set nor remove them; a trailing `*` is a prefix, as in the removed variables.
    /// `ZDOTDIR` and `XDG_DATA_DIRS` carry the hooks, so the person's own values of them are handed to the shell by the package, not through this text.
    public static let managed = ["TERM", "COLORTERM", "TERM_PROGRAM", "LANG", "ZDOTDIR", "XDG_DATA_DIRS", "CARRIER_TERM_*"]

    /// `name` is one of the managed variables.
    static func isManaged(_ name: String) -> Bool { managed.contains { overlaps($0, name) } }

    /// Whether a name or a `PREFIX*` can match a name the other one matches.
    private static func overlaps(_ a: String, _ b: String) -> Bool {
        let (stemA, stemB) = (a.hasSuffix("*") ? String(a.dropLast()) : a, b.hasSuffix("*") ? String(b.dropLast()) : b)
        switch (a.hasSuffix("*"), b.hasSuffix("*")) {
        case (false, false): return a == b
        case (true, false): return b.hasPrefix(stemA)
        case (false, true): return a.hasPrefix(stemB)
        case (true, true): return stemA.hasPrefix(stemB) || stemB.hasPrefix(stemA)
        }
    }

    /// A control character other than a tab: a NUL ends a C string and would cut the variable, and the rest is not text.
    private static func hasControlCharacter(_ text: String) -> Bool {
        text.unicodeScalars.contains { $0.properties.generalCategory == .control && $0 != "\t" }
    }

    /// The lines of a text as typed: trimmed, the blank ones left out, each with its number in the text.
    private static func lines(_ text: String) -> [(number: Int, text: String)] {
        text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated().compactMap { index, line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            return trimmed.isEmpty ? nil : (index + 1, trimmed)
        }
    }

    /// A variable's name: letters, digits and `_`, not starting with a digit.
    private static func isName(_ text: Substring) -> Bool {
        func isWord(_ scalar: Unicode.Scalar, digit: Bool) -> Bool {
            ("a"..."z").contains(scalar) || ("A"..."Z").contains(scalar) || scalar == "_" || (digit && ("0"..."9").contains(scalar))
        }
        guard let first = text.unicodeScalars.first else { return false }
        return isWord(first, digit: false) && text.unicodeScalars.allSatisfy { isWord($0, digit: true) }
    }

    /// `NAME=value`: the value is everything after the first `=`, as typed (quotes are part of it); `nil` when there is no `=` or the name is not one.
    private static func assignment(_ line: String) -> (name: String, value: String)? {
        guard let equals = line.firstIndex(of: "="), isName(line[..<equals]) else { return nil }
        return (String(line[..<equals]), String(line[line.index(after: equals)...]))
    }

    /// A name, or a prefix of one followed by `*` (`CLAUDE_*`).
    private static func isRemovable(_ line: String) -> Bool {
        line.hasSuffix("*") ? isName(line.dropLast()) : isName(Substring(line))
    }

    /// The variables of what was typed, the last of a repeated name winning, or the first line that is not `NAME=value`.
    public static func parse(_ text: String) -> Result<[String: String], TerminalShellRefusal> {
        var variables: [String: String] = [:]
        for (number, line) in lines(text) {
            guard let pair = assignment(line) else { return .failure(.notAssignment(line: number)) }
            if isManaged(pair.name) { return .failure(.managed(line: number, name: pair.name)) }
            if hasControlCharacter(pair.value) { return .failure(.controlCharacter(line: number)) }
            variables[pair.name] = pair.value
        }
        return .success(variables)
    }

    /// The names to remove from what was typed, each once and in the order typed, or the first line that is neither a name nor a `PREFIX*`.
    public static func parseRemoved(_ text: String) -> Result<[String], TerminalShellRefusal> {
        var names: [String] = []
        for (number, line) in lines(text) {
            guard isRemovable(line) else { return .failure(.notAName(line: number)) }
            if isManaged(line) { return .failure(.managed(line: number, name: line)) }
            if names.contains(line) == false { names.append(line) }
        }
        return .success(names)
    }

    /// What a text that has been stored gives a pane: a line that is not valid or that touches a managed variable (the preference edited by hand) is left out, the rest is used.
    public static func variables(in text: String) -> [String: String] {
        lines(text).reduce(into: [:]) { variables, line in
            if let pair = assignment(line.text), isManaged(pair.name) == false, hasControlCharacter(pair.value) == false { variables[pair.name] = pair.value }
        }
    }

    public static func removed(in text: String) -> [String] {
        lines(text).map(\.text).filter { isRemovable($0) && isManaged($0) == false }.reduce(into: []) { names, name in if names.contains(name) == false { names.append(name) } }
    }

    /// The text to store: its lines trimmed and the blank ones gone, so the row shows what is kept.
    public static func normalized(_ text: String) -> String { lines(text).map(\.text).joined(separator: "\n") }

    /// The person's variables first and the app's over them: a variable the app sets for its own features (an account's Claude or Codex folder) cannot be replaced.
    /// A managed name in `person` is dropped, whatever the app gives.
    public static func merged(person: [String: String], app: [String: String]) -> [String: String] {
        person.filter { isManaged($0.key) == false }.merging(app) { _, app in app }
    }

    /// What the app removes, then what the person added to it, each once.
    public static func unset(app: [String], person: [String]) -> [String] {
        app + person.filter { app.contains($0) == false && isManaged($0) == false }
    }
}
