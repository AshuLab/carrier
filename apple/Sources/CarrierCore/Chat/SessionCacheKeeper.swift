import Foundation

/// Keeps the session cache in step with the sessions lists (ADR 0094): the file of a session goes when the host's list no longer has it, when the person deletes it, and the folder of a host
/// goes when the host is removed. A cache folder is named after a database, and the app learns which host a database belongs to from the lists: a folder with a file of a session that a
/// host listed is that host's, and says so in a `host` file inside it. Everything runs on this actor, off the main thread, and what cannot be removed is logged and left for the next list.
public actor SessionCacheKeeper {
    private let root: URL
    private let files = FileManager.default
    private let log: @Sendable (String) -> Void

    private let limit: @Sendable () -> Int?

    /// The app's one, over its cache folder and with the limit chosen in Settings; none when the app has no cache folder (`SessionCache.appRoot`).
    public static let app = SessionCache.appRoot.map { SessionCacheKeeper(root: $0, limit: { CacheLimit.bytes() }) }

    public init(root: URL, limit: @escaping @Sendable () -> Int? = { nil }, log: @escaping @Sendable (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) }) {
        self.root = root
        self.log = log
        self.limit = limit
    }

    /// What an app with no follower (the iPhone) does with the cache for as long as it runs: keeps and shows the hosts' lists, sweeps once, and follows the lists and the hosts that go.
    @MainActor public func keep(with connections: HostConnections, all: AllSessions) {
        connections.keepLists(in: root)
        let hosts = Set(connections.connections.map(\.id))
        let changes = all.updates()
        Task {
            await sweep(keeping: hosts)
            for await change in changes {
                if connections.connection(for: change.host) == nil { await removed(host: change.host) } else { await reconcile(with: change) }
            }
        }
    }

    /// At app start: drops the folders of other formats (a format bump leaves the old plain-text transcripts behind) and the temporary files a `prepend` cut short left in the others.
    /// With `hosts`, the ones the app has, what is of another host goes too. An app that has never kept lists (the iPhone before this) never claimed a folder either, so its unclaimed ones go once.
    public func sweep(keeping hosts: Set<String>? = nil) {
        defer { trim() }
        if let hosts { drop(allBut: hosts) }
        do { try SessionCache.removeOtherFormats(in: root) } catch { log("session cache: could not remove the folders of other formats: \(error.localizedDescription)") }
        for folder in folders() {
            for name in ((try? files.contentsOfDirectory(atPath: folder.path)) ?? []) where name.hasSuffix(".jsonl.tmp") { remove(folder.appendingPathComponent(name)) }
        }
    }

    /// Deletes the files of the host's sessions that its list does not have, archived ones counting as in it. Only a list the host answered in full says a session is gone
    /// (`HostSessions.canPrune`): one that is stale, or was not read, deletes nothing. A file written after the list was read is not judged by it.
    public func reconcile(with list: HostSessions) {
        defer { trim() }
        guard list.canPrune, let readAt = list.answeredAt else { return }
        let listed = Set(list.rows.map(\.id))
        for folder in folders() {
            let names = sessions(in: folder)
            let holder = owner(of: folder)
            if holder == nil, names.contains(where: listed.contains) { claim(folder, for: list.host) } else if holder != list.host { continue }
            for name in names where listed.contains(name) == false {
                let url = file(name, in: folder)
                // `modified` is nil for a file that vanished meanwhile: nothing to delete
                guard let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate, modified < readAt else { continue }
                remove(url)
            }
        }
    }

    /// The person deleted the session: its file goes now, from the folder of its host (or one no host has claimed yet).
    public func deleted(_ key: SessionKey) {
        guard (try? SessionCache.check(key.id)) != nil else { return }
        for folder in folders() where [nil, key.host].contains(owner(of: folder)) {
            let url = file(key.id, in: folder)
            if files.fileExists(atPath: url.path) { remove(url) }
        }
    }

    private func drop(allBut hosts: Set<String>) {
        let lists = HostListsCache.folder(in: root)
        let neverSwept = files.fileExists(atPath: lists.path) == false
        for folder in folders() {
            if let owner = owner(of: folder) { if hosts.contains(owner) == false { remove(folder) } } else if neverSwept { remove(folder) }
        }
        for name in (try? files.contentsOfDirectory(atPath: lists.path)) ?? [] where hosts.contains(name) == false { remove(lists.appendingPathComponent(name)) }
        do { try files.createDirectory(at: lists, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]) } catch {
            log("session cache: could not make the lists folder: \(error.localizedDescription)")
        }
    }

    /// The person removed the host in Settings: the folder of its database goes whole, and its lists.
    public func removed(host: String) {
        HostListsCache(root: root, host: host)?.remove()
        for folder in folders() where owner(of: folder) == host { remove(folder) }
    }

    /// The bytes of everything kept.
    public func size() -> Int {
        let found = files.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey])?.compactMap { $0 as? URL } ?? []
        return found.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
    }

    /// The person cleared the cache: every transcript and list goes. The service has them all.
    public func clear() {
        let lists = HostListsCache.folder(in: root)
        folders().forEach(remove)
        for name in (try? files.contentsOfDirectory(atPath: lists.path)) ?? [] { remove(lists.appendingPathComponent(name)) }
    }

    /// Over the limit, the transcripts used longest ago go first; the newest stays, as it may be on screen.
    public func trim() {
        guard let limit = limit() else { return }
        var over = size() - limit
        guard over > 0 else { return }
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        let transcripts = folders().flatMap { folder in sessions(in: folder).map { file($0, in: folder) } }
            .compactMap { url in (try? url.resourceValues(forKeys: keys)).map { (url: url, used: $0.contentModificationDate ?? .distantPast, size: $0.fileSize ?? 0) } }
            .sorted { $0.used < $1.used }
        for transcript in transcripts.dropLast() where over > 0 {
            remove(transcript.url)
            over -= transcript.size
        }
    }

    // MARK: - Files

    /// The cache folders of this format: `v<format>-<database id>`.
    private func folders() -> [URL] {
        let prefix = "v\(SessionCache.format)-"
        let names = (try? files.contentsOfDirectory(atPath: root.path)) ?? []
        return names.filter { $0.hasPrefix(prefix) }.map { root.appendingPathComponent($0, isDirectory: true) }
    }

    private func sessions(in folder: URL) -> [String] {
        ((try? files.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasSuffix(".jsonl") }.map { String($0.dropLast(".jsonl".count)) }
    }

    private func file(_ session: String, in folder: URL) -> URL { folder.appendingPathComponent(session + ".jsonl") }

    private func owner(of folder: URL) -> String? {
        try? String(contentsOf: folder.appendingPathComponent("host"), encoding: .utf8)
    }

    // ponytail: one host per folder; two hosts that reach the same database (a duplicate) share it, and removing the one that claimed it drops a cache the other rebuilds
    private func claim(_ folder: URL, for host: String) {
        let url = folder.appendingPathComponent("host")
        guard files.createFile(atPath: url.path, contents: Data(host.utf8), attributes: [.posixPermissions: 0o600]) else {
            return log("session cache: could not mark \(folder.lastPathComponent) as the folder of host \(host)")
        }
    }

    private func remove(_ url: URL) {
        do { try files.removeItem(at: url) } catch { log("session cache: could not remove \(url.lastPathComponent): \(error.localizedDescription)") }
    }
}
