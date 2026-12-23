import Foundation

/// The last sessions lists and offers one host answered (ADR 0094), kept as the lines the host sent them in `<root>/lists/<host id>/`, so an app that opens has rows to show before the host answers, or when it never does.
/// What does not read is nothing kept. The file's date is when the host last said it. The folder is the person's alone and left out of backups.
struct HostListsCache: Sendable {
    enum Name: String { case active, archived, offers }

    private let folder: URL

    static func folder(in root: URL) -> URL { root.appendingPathComponent("lists", isDirectory: true) }

    init?(root: URL, host: String) {
        guard (try? SessionCache.check(host)) != nil else { return nil }
        folder = Self.folder(in: root).appendingPathComponent(host, isDirectory: true)
    }

    private func file(_ name: Name) -> URL { folder.appendingPathComponent(name.rawValue + ".json") }

    func save(_ line: Data, as name: Name) {
        do {
            let files = FileManager.default
            try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            var excluded = folder
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try excluded.setResourceValues(values)
            try line.write(to: file(name), options: .atomic)
            try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file(name).path)
        } catch { NSLog("Carrier: could not keep the host's %@: %@", name.rawValue, error.localizedDescription) }
    }

    /// The host said the same again; false when there is no file to date (the person cleared the cache), and it is written again.
    func touch(_ name: Name) -> Bool {
        (try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file(name).path)) != nil
    }

    func load<Reply: Decodable>(_ name: Name, as type: Reply.Type) -> (reply: Reply, at: Date)? {
        let url = file(name)
        guard let bytes = try? Data(contentsOf: url), let line = try? JSONDecoder().decode(KeptLine<Reply>.self, from: bytes),
            let at = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        else { return nil }
        return (line.data, at)
    }

    func remove() {
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        do { try FileManager.default.removeItem(at: folder) } catch { NSLog("Carrier: could not remove a host's kept lists: %@", error.localizedDescription) }
    }
}

private struct KeptLine<Reply: Decodable>: Decodable { let data: Reply }

/// A reply with the line it came in, which is what is kept of it.
struct Lined<Reply: Decodable & Sendable>: Decodable, Sendable {
    let reply: Reply
    let line: Data?

    init(from decoder: Decoder) throws {
        reply = try Reply(from: decoder)
        line = decoder.userInfo[.rawReply] as? Data
    }
}
