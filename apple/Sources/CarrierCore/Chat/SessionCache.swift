import Foundation
import Synchronization

/// Why the cache refused: the events do not follow (or precede) what the file holds, or a name is not one the cache writes.
public enum SessionCacheError: Error, Equatable {
    case notContiguous
    case badName(String)
}

/// The session cache (ADR 0094): one file of chat events per session, one decoded event per line, kept at `<root>/v<format>-<dbId>/<session>.jsonl`.
/// A file is one unbroken stretch of the transcript that only grows at its ends: `append` adds after the last event, `prepend` puts older ones in front by replacing
/// the file from a temporary one beside it. Everything goes through this actor, off the main thread; the events of one call are written together.
/// Nothing else reads these files, and the service stays the authority: a file that is missing or unreadable is simply empty.
public actor SessionCache {
    /// Changes with any change of what a `ChatEvent` writes (`SessionCacheTests` holds the keys of each format): a folder of another format is dropped, not converted.
    public static let format = 2

    /// The app's folder for the cache, in the caches folder that backups leave out; `CARRIER_SESSION_CACHE` names another one, and `--fixture` has none unless it does,
    /// as a run on the fixture must not touch what a real run kept.
    public static var appRoot: URL? {
        if let named = ProcessInfo.processInfo.environment["CARRIER_SESSION_CACHE"], named.isEmpty == false { return URL(fileURLWithPath: named, isDirectory: true) }
        guard CommandLine.arguments.contains("--fixture") == false else { return nil }
        return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("dev.ashulab.carrier", isDirectory: true).appendingPathComponent("sessions", isDirectory: true)
    }

    private let root: URL
    private let folder: URL
    private let files = FileManager.default

    public init(root: URL, dbId: String) throws {
        try Self.check(dbId)
        self.root = root
        folder = root.appendingPathComponent("v\(Self.format)-\(dbId)", isDirectory: true)
    }

    private static let instances = Mutex<[String: SessionCache]>([:])

    /// The one store of a folder: a conversation and the follower of a session in the background write the same file, and the actor is what puts their writes in order.
    public static func shared(root: URL, dbId: String) throws -> SessionCache {
        try instances.withLock { instances in
            let name = root.appendingPathComponent(dbId).path
            if let held = instances[name] { return held }
            let made = try SessionCache(root: root, dbId: dbId)
            instances[name] = made
            return made
        }
    }

    /// The database whose folder under `root` holds a file of `session`, so a conversation finds its cache before the host has said which database it talks to; nil when none does.
    /// Session ids are unique across hosts, so a file in a folder is that session's.
    public static func database(of session: String, in root: URL) -> String? {
        guard (try? check(session)) != nil, let names = try? FileManager.default.contentsOfDirectory(atPath: root.path) else { return nil }
        let prefix = "v\(format)-"
        return names.lazy.filter { $0.hasPrefix(prefix) && FileManager.default.fileExists(atPath: root.appendingPathComponent($0).appendingPathComponent(session + ".jsonl").path) }
            .first.map { String($0.dropFirst(prefix.count)) }
    }

    /// The first and last id the session's file holds; nil when there is no file or it holds nothing.
    public func ids(of session: String) throws -> ClosedRange<Int>? {
        let held = try read(session)
        guard let first = held.first, let last = held.last else { return nil }
        return try id(of: first)...id(of: last)
    }

    /// The id of the last event the file holds, read from the end of the file; nil when there is no file or it holds nothing.
    public func lastId(of session: String) throws -> Int? {
        try Self.check(session)
        guard files.fileExists(atPath: file(session).path), let (line, _) = try lastLine(of: file(session)) else { return nil }
        return try id(of: line)
    }

    /// The newest `count` events, in order.
    public func tail(of session: String, count: Int) throws -> [ChatEvent] {
        try read(session).suffix(count).map(decode)
    }

    /// The newest `count` events before `id`, in order. The ids only grow, so the place of `id` is found by halves and only the events answered are decoded.
    public func before(_ id: Int, in session: String, count: Int) throws -> [ChatEvent] {
        let held = try read(session)
        var low = 0, high = held.count
        while low < high {
            let middle = (low + high) / 2
            if try self.id(of: held[middle]) < id { low = middle + 1 } else { high = middle }
        }
        return try held[..<low].suffix(count).map(decode)
    }

    /// Adds events after the last one the file holds, skipping the ones it already holds (a conversation and a follower read the same events); refuses events that are not in order.
    /// Only the end of the file is read, so an append costs the size of one line and not of the transcript.
    public func append(_ events: [ChatEvent], to session: String) throws {
        try Self.check(session)
        guard Self.ascending(events) else { throw SessionCacheError.notContiguous }
        let url = file(session)
        if files.fileExists(atPath: url.path), let (line, _) = try lastLine(of: url, repairing: true) {
            let last = try id(of: line)
            let fresh = events.filter { $0.id > last }
            guard fresh.isEmpty == false else { return }
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: lines(fresh))
        } else {
            guard events.isEmpty == false else { return }
            try write(lines(events), to: url)
        }
        try keepOutOfBackups(url)
    }

    /// Puts older events in front of the first one the file holds, replacing the file atomically; refuses ones whose ids are not before it.
    public func prepend(_ events: [ChatEvent], to session: String) throws {
        guard let last = events.last else { return }
        try Self.check(session)
        guard Self.ascending(events) else { throw SessionCacheError.notContiguous }
        var data = try lines(events)
        if let held = try finished(session), let first = held.split(separator: 0x0A).first {
            guard last.id < (try id(of: Data(first))) else { throw SessionCacheError.notContiguous }
            data.append(held)
        }
        try write(data, to: file(session))
        try keepOutOfBackups(file(session))
    }

    /// The person opened the session: what goes for room starts with the ones used longest ago.
    public func touch(_ session: String) throws {
        try Self.check(session)
        try files.setAttributes([.modificationDate: Date()], ofItemAtPath: file(session).path)
    }

    public func remove(_ session: String) throws {
        try Self.check(session)
        try removeIfThere(file(session))
    }

    /// Everything the cache holds of one database, this one included.
    public func removeDatabase(_ dbId: String) throws {
        try Self.check(dbId)
        try removeIfThere(root.appendingPathComponent("v\(Self.format)-\(dbId)", isDirectory: true))
    }

    /// Every folder of a format that is not this one, at app start (`SessionCacheKeeper.sweep`): the transcripts in them are plain text that nothing reads any more.
    static func removeOtherFormats(in root: URL) throws {
        let files = FileManager.default
        guard files.fileExists(atPath: root.path) else { return }
        for name in try files.contentsOfDirectory(atPath: root.path) where name.range(of: #"^v\d+-."#, options: .regularExpression) != nil && !name.hasPrefix("v\(format)-") {
            try files.removeItem(at: root.appendingPathComponent(name, isDirectory: true))
        }
    }

    // MARK: - Files

    private func file(_ session: String) -> URL { folder.appendingPathComponent(session + ".jsonl") }

    /// Names come from the host, so they are checked before they reach a path.
    static func check(_ name: String) throws {
        guard name.range(of: #"^[A-Za-z0-9_-]{1,128}$"#, options: .regularExpression) != nil else { throw SessionCacheError.badName(name) }
    }

    private static func ascending(_ events: [ChatEvent]) -> Bool {
        zip(events, events.dropFirst()).allSatisfy { $0.id < $1.id }
    }

    private func lines(_ events: [ChatEvent]) throws -> Data {
        let encoder = JSONEncoder()
        var data = Data()
        for event in events {
            data.append(try encoder.encode(event))
            data.append(0x0A)
        }
        return data
    }

    private let decoder = JSONDecoder()

    private struct Numbered: Decodable { let id: Int }

    private func decode(_ line: Data) throws -> ChatEvent { try decoder.decode(ChatEvent.self, from: line) }

    private func id(of line: Data) throws -> Int { try decoder.decode(Numbered.self, from: line).id }

    /// The last finished line of a file and where the finished part ends, read from the end in growing windows; with `repairing`, a last line with no newline (a write cut short) is cut off the file.
    /// nil when the file holds no finished line.
    private func lastLine(of url: URL, repairing: Bool = false) throws -> (line: Data, end: UInt64)? {
        let handle = try FileHandle(forUpdating: url)
        defer { try? handle.close() }
        let size = try handle.seekToEnd()
        var window: UInt64 = 64 * 1024
        while true {
            let start = size > window ? size - window : 0
            try handle.seek(toOffset: start)
            let data = try handle.read(upToCount: Int(size - start)) ?? Data()
            if let newline = data.lastIndex(of: 0x0A) {
                let before = data[data.startIndex..<newline]
                let from = before.lastIndex(of: 0x0A).map { $0 + 1 } ?? (start == 0 ? data.startIndex : nil)
                if let from {
                    let end = start + UInt64(newline - data.startIndex) + 1
                    if repairing && end < size { try handle.truncate(atOffset: end) }
                    return (Data(data[from..<newline]), end)
                }
            } else if start == 0 {
                if repairing && size > 0 { try handle.truncate(atOffset: 0) }
                return nil
            }
            window *= 2
        }
    }

    private func read(_ session: String) throws -> [Data] {
        try finished(session)?.split(separator: 0x0A) ?? []
    }

    /// The finished lines of a session's file, newline included. A last line with no newline was cut short and is not one: with `repairing` it is cut off the file too, so the next write starts on a line of its own.
    private func finished(_ session: String, repairing: Bool = false) throws -> Data? {
        try Self.check(session)
        let url = file(session)
        guard files.fileExists(atPath: url.path) else { return nil }
        let data = try Data(contentsOf: url)
        let complete = data.prefix(data.lastIndex(of: 0x0A).map { $0 + 1 } ?? 0)
        if repairing && complete.count < data.count {
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.truncate(atOffset: UInt64(complete.count))
        }
        return complete.isEmpty ? nil : Data(complete)
    }

    /// The file is written beside itself and moved into place, so a reader sees the old file or the new one; the folder and the file are the person's alone.
    private func write(_ data: Data, to url: URL) throws {
        try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        try keepOutOfBackups(folder)
        let temporary = folder.appendingPathComponent(url.lastPathComponent + ".tmp")
        guard files.createFile(atPath: temporary.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        if files.fileExists(atPath: url.path) {
            _ = try files.replaceItemAt(url, withItemAt: temporary)
        } else {
            try files.moveItem(at: temporary, to: url)
        }
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    /// After every save and every replacement: a replaced file is a new one, with none of the old one's flags.
    private func keepOutOfBackups(_ url: URL) throws {
        var url = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }

    private func removeIfThere(_ url: URL) throws {
        if files.fileExists(atPath: url.path) { try files.removeItem(at: url) }
    }
}
