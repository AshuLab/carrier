import Foundation

/// A value kept in a JSON file of its own that says which schema it is written in.
public protocol VersionedState: Codable, Sendable {
    static var currentSchemaVersion: Int { get }
    var schemaVersion: Int { get }
}

/// Reason a state file could not be loaded.
public enum StateFileRejection: Equatable, Sendable {
    case unreadable
    case corrupt(backedUp: Bool)
    case unsupportedSchema(Int)
}

/// Outcome of reading a state file at launch.
public enum StateFileLoad<Value: Sendable>: Sendable {
    case missing
    case loaded(Value)
    case rejected(StateFileRejection)
}

extension StateFileLoad: Equatable where Value: Equatable {}

/// Pure file-store seam of the app's own state under `<Carrier folder>/app/state` (`terminals.json`, `terminal-sidebar.json`): written atomically
/// with `0600`, a corrupt file moved aside, a file of another schema left as it is. `fileURL: nil` disables disk I/O (`--fixture`, `--selftest`, tests).
public struct StateFile<Value: VersionedState>: Sendable {
    public let fileURL: URL?
    private let label: String
    private let log: @Sendable (String) -> Void
    private let now: @Sendable () -> Date

    public init(
        fileURL: URL?, label: String,
        log: @escaping @Sendable (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) },
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.fileURL = fileURL
        self.label = label
        self.log = log
        self.now = now
    }

    public func loadResult() -> StateFileLoad<Value> {
        guard let fileURL else { return .missing }
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return .missing
        }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            log("could not read \(label) at \(fileURL.path): \(error.localizedDescription)")
            return .rejected(.unreadable)
        }
        // Probe schemaVersion before decoding the full snapshot so future schemas with changed fields
        // are recognized cleanly and write-protected instead of being misclassified as corrupt JSON.
        if let header = try? JSONDecoder().decode(SchemaVersionHeader.self, from: data),
           header.schemaVersion != Value.currentSchemaVersion {
            log("ignoring \(label) at \(fileURL.path) with unsupported schemaVersion \(header.schemaVersion)")
            return .rejected(.unsupportedSchema(header.schemaVersion))
        }
        let decoded: Value
        do {
            decoded = try JSONDecoder().decode(Value.self, from: data)
        } catch {
            let reason = error.localizedDescription
            if let backupURL = backupCorruptFile(at: fileURL) {
                log("could not decode \(label) at \(fileURL.path): \(reason); moved corrupt file to \(backupURL.lastPathComponent)")
                return .rejected(.corrupt(backedUp: true))
            }
            log("could not decode \(label) at \(fileURL.path): \(reason)")
            return .rejected(.corrupt(backedUp: false))
        }
        guard decoded.schemaVersion == Value.currentSchemaVersion else {
            log("ignoring \(label) at \(fileURL.path) with unsupported schemaVersion \(decoded.schemaVersion)")
            return .rejected(.unsupportedSchema(decoded.schemaVersion))
        }
        return .loaded(decoded)
    }

    private struct SchemaVersionHeader: Decodable {
        let schemaVersion: Int
    }

    @discardableResult
    public func save(_ value: Value) -> Bool {
        guard let fileURL else { return false }
        do {
            let folder = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(
                at: folder,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(value)
            let tempURL = folder.appendingPathComponent(".\(fileURL.lastPathComponent).tmp.\(UUID().uuidString)")
            do {
                try Self.writeExclusivePrivateFile(data, to: tempURL)
                _ = try FileManager.default.replaceItemAt(fileURL, withItemAt: tempURL)
            } catch {
                try? FileManager.default.removeItem(at: tempURL)
                throw error
            }
            do {
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
            } catch {
                log("saved \(label) at \(fileURL.path), but failed to confirm 0600 permissions: \(error.localizedDescription)")
            }
            return true
        } catch {
            log("could not save \(label) at \(fileURL.path): \(error.localizedDescription)")
            return false
        }
    }

    private func backupCorruptFile(at fileURL: URL) -> URL? {
        let folder = fileURL.deletingLastPathComponent()
        let stamp = Int(now().timeIntervalSince1970)
        var candidate = folder.appendingPathComponent("\(fileURL.lastPathComponent).bak.\(stamp)")
        if FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(fileURL.lastPathComponent).bak.\(stamp).\(UUID().uuidString.prefix(8))")
        }
        do {
            try FileManager.default.moveItem(at: fileURL, to: candidate)
            return candidate
        } catch {
            log("could not back up corrupt \(label) at \(fileURL.path): \(error.localizedDescription)")
            return nil
        }
    }

    private static func writeExclusivePrivateFile(_ data: Data, to url: URL) throws {
        let fd = open(url.path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
        guard fd >= 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        // Enforce 0600 even if process umask restricted or altered creation bits.
        _ = fchmod(fd, 0o600)
        try handle.write(contentsOf: data)
    }
}
