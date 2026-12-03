import Foundation

/// Why Settings › Terminal › Shell and new terminals › Shell does not take what was typed.
public enum TerminalShellPathRefusal: Error, Equatable, Sendable {
    case notAbsolute
    case notExecutable

    public func message(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .notAbsolute: Copy.terminalShellNotAbsolute(bundle: bundle, locale: locale)
        case .notExecutable: Copy.terminalShellNotExecutable(bundle: bundle, locale: locale)
        }
    }
}

extension TerminalSettings {
    /// A regular file the person's account can run, not a folder (a folder has the execute bit too).
    public static func isProgramOnDisk(_ path: String) -> Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && isFolder.boolValue == false
            && FileManager.default.isExecutableFile(atPath: path)
    }

    /// What the Shell row stores for what was typed: `nil` for nothing (the login shell), the trimmed absolute path of a program, or why not.
    public static func checkShellPath(_ typed: String, isProgram: (String) -> Bool = isProgramOnDisk) -> Result<String?, TerminalShellPathRefusal> {
        let path = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if path.isEmpty { return .success(nil) }
        guard path.hasPrefix("/") else { return .failure(.notAbsolute) }
        guard isProgram(path) else { return .failure(.notExecutable) }
        return .success(path)
    }

    /// The program a new pane runs as its shell: the one Settings names while it is still a program, else `$SHELL` when that is a path, else `/bin/zsh`.
    public func shellProgram(environment: [String: String], isProgram: (String) -> Bool = isProgramOnDisk) -> String {
        if let shellPath, isProgram(shellPath) { return shellPath }
        return environment["SHELL"].flatMap { $0.hasPrefix("/") ? $0 : nil } ?? "/bin/zsh"
    }
}
