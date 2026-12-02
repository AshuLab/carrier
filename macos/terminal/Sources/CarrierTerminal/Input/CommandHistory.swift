import Foundation

/// The commands the native editor can bring back: the shell's history file, then what ran in this session.
/// Oldest first, each command once (a repeat moves to the newest place), at most `limit`.
struct CommandHistory: Equatable, Sendable {
    private(set) var entries: [String] = []
    let limit: Int

    init(limit: Int) { self.limit = max(limit, 0) }

    /// A command that ran. Not kept: an empty one, and one starting with a space (zsh's `HIST_IGNORE_SPACE`: the
    /// person asked for it not to be remembered).
    mutating func add(_ command: String) {
        let command = command.trimmingCharacters(in: .newlines)
        guard limit > 0, command.trimmingCharacters(in: .whitespaces).isEmpty == false, command.first != " " else { return }
        entries.removeAll { $0 == command }
        entries.append(command)
        if entries.count > limit { entries.removeFirst(entries.count - limit) }
    }

    /// Older commands (the history file, read after the session started) go before the ones already here.
    /// One pass from the newest with a set: a 100,000-line file merges in milliseconds.
    mutating func prepend(_ older: [String]) {
        guard limit > 0 else { return }
        var seen = Set<String>()
        var kept: [String] = []
        for command in (older + entries).reversed() where kept.count < limit {
            let command = command.trimmingCharacters(in: .newlines)
            guard command.trimmingCharacters(in: .whitespaces).isEmpty == false, command.first != " ",
                  seen.insert(command).inserted else { continue }
            kept.append(command)
        }
        entries = kept.reversed()
    }

    /// The newest entry before `index` (nil: from the newest) that starts with `prefix` and is not `prefix` itself.
    func older(than index: Int?, prefix: String) -> Int? {
        let end = min(index ?? entries.count, entries.count)
        return (0..<end).last { entries[$0].hasPrefix(prefix) && entries[$0] != prefix }
    }

    /// The oldest entry after `index` that starts with `prefix`, nil past the newest.
    func newer(than index: Int, prefix: String) -> Int? {
        guard index + 1 < entries.count else { return nil }
        return (index + 1..<entries.count).first { entries[$0].hasPrefix(prefix) && entries[$0] != prefix }
    }

    /// Newest first, the ones containing `query` (ignoring case); an empty query lists the newest.
    func search(_ query: String, limit: Int) -> [String] {
        // Lazy: it stops at `limit` matches, so a common query reads only the newest entries.
        let newestFirst = entries.reversed().lazy
        guard query.isEmpty == false else { return Array(newestFirst.prefix(limit)) }
        return Array(newestFirst.filter { $0.localizedCaseInsensitiveContains(query) }.prefix(limit))
    }

    /// The commands in a zsh history file, oldest first: plain lines or `EXTENDED_HISTORY`'s `: <start>:<elapsed>;`,
    /// a trailing `\` joining a multi-line command, and zsh's metafied bytes (`0x83` then the byte xor 32) undone.
    static func parseZsh(_ data: Data) -> [String] {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(data.count)
        var meta = false
        for byte in data {
            if meta {
                bytes.append(byte ^ 0x20)
                meta = false
            } else if byte == 0x83 {
                meta = true
            } else {
                bytes.append(byte)
            }
        }
        let text = String(decoding: bytes, as: UTF8.self)
        var commands: [String] = []
        var pending: String?
        for var line in text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            if pending == nil, line.hasPrefix(": "), let semicolon = line.firstIndex(of: ";"),
               line[line.index(line.startIndex, offsetBy: 2)..<semicolon].allSatisfy({ $0.isNumber || $0 == ":" }) {
                line = String(line[line.index(after: semicolon)...])
            }
            if line.hasSuffix("\\") {
                pending = (pending.map { $0 + "\n" } ?? "") + line.dropLast()
                continue
            }
            let command = (pending.map { $0 + "\n" } ?? "") + line
            pending = nil
            if command.isEmpty == false { commands.append(command) }
        }
        if let pending, pending.isEmpty == false { commands.append(pending) }
        return commands
    }

    /// bash's history file: one command per line, and `#<seconds>` before each when `HISTTIMEFORMAT` is set.
    /// A command of several lines was saved as several (unless `lithist`), so each line comes back on its own.
    static func parseBash(_ data: Data) -> [String] {
        String(decoding: data, as: UTF8.self).split(separator: "\n").compactMap { line in
            let isTime = line.first == "#" && line.count > 1 && line.dropFirst().allSatisfy(\.isNumber)
            return isTime || line.isEmpty ? nil : String(line)
        }
    }

    /// fish's history file: `- cmd: <command>` entries (then `when:` and `paths:` lines), the command with `\\` and
    /// `\n` escaped.
    static func parseFish(_ data: Data) -> [String] {
        String(decoding: data, as: UTF8.self).split(separator: "\n").compactMap { line in
            guard line.hasPrefix("- cmd: ") else { return nil }
            var command = "", escaped = false
            for char in line.dropFirst("- cmd: ".count) {
                if escaped {
                    command.append(char == "n" ? "\n" : char)
                    escaped = false
                } else if char == "\\" {
                    escaped = true
                } else {
                    command.append(char)
                }
            }
            return command.isEmpty ? nil : command
        }
    }

    /// The tail of `shell`'s history file at `path`, at most `maxBytes`, parsed.
    static func read(at path: String, shell: ShellKind, maxBytes: Int) -> [String] {
        guard let data = readTail(at: path, maxBytes: maxBytes) else { return [] }
        switch shell {
        case .zsh: return parseZsh(data)
        case .bash: return parseBash(data)
        case .fish: return parseFish(data)
        }
    }

    /// The tail of the file at `path`, at most `maxBytes`; nil when it is not a regular file (a FIFO or a device would
    /// block or never end) or cannot be read. A symbolic link is followed (dotfile managers link it).
    /// Opened without blocking and checked on the open descriptor, so nothing can swap a FIFO in between.
    static func readTail(at path: String, maxBytes: Int) -> Data? {
        let fd = open((path as NSString).expandingTildeInPath, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG else {
            close(fd)
            return nil
        }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        do {
            let size = try handle.seekToEnd()
            let start = size > UInt64(maxBytes) ? size - UInt64(maxBytes) : 0
            try handle.seek(toOffset: start)
            var data = try handle.readToEnd() ?? Data()
            // Started mid-file: the first line is likely cut, drop it.
            if start > 0, let newline = data.firstIndex(of: 0x0A) { data = data[(newline + 1)...] }
            return data
        } catch {
            NSLog("CarrierTerminal: could not read the shell's history: \(error)")
            return nil
        }
    }
}

/// The list above the editor: Ctrl+R's history or Tab's completions. The keys stay in the editor.
public struct InputMenu: Equatable, Sendable {
    public enum Kind: Sendable {
        /// Ctrl+R: what is typed filters the history, newest first.
        case history
        /// Tab: what can replace the word before the cursor.
        case completion
    }

    public struct Item: Equatable, Hashable, Sendable {
        public enum Kind: Sendable { case history, folder, file, command, subcommand, branch }
        /// What the list shows (a folder ends in `/`).
        public let display: String
        public let kind: Kind
        /// What goes in the editor in place of the word (escaped for the shell).
        let replacement: String
        /// A space goes after it: anything but a folder, which is usually followed by more of the path.
        var isWholeWord: Bool { kind != .folder }
    }

    public let kind: Kind
    /// History: newest first. Completion: in order. The view shows the first item next to the editor for the history,
    /// at the top for completions.
    public internal(set) var items: [Item]
    /// An index in `items`.
    public internal(set) var selected = 0
    /// The text the items match, for the view to highlight.
    public internal(set) var query: String
    /// What was in the editor before, given back on Esc.
    let original: String
    /// Completion: the editor's text before the word, and every item before filtering by what is typed after.
    var before = ""
    var all: [Item] = []
}
