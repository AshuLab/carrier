import Foundation

// What the fixture sessions service answers for the upload of a file (src/sessions/attachment-uploads.ts): the same four requests, the same checks and codes, the file written to the fixture home's
// `sessions/pending/<id>/<name>` (through `<id>.part` while it is not whole), so `--fixture --fixture-hosts` can attach to a draft on any host. What the real host does that this does not: it holds an upload
// with the connection that began it (here an upload belongs to the fixture), and it caps the folder's bytes and the uploads open at once.

extension FixtureServer {
    /// The reply to an upload request, or nil for one that is not well formed.
    func attachmentReply(_ id: Int, _ request: [String: Any]) -> Data? { uploads.reply(id, request, pending: CarrierPlaces(folder: home).sessionsPending) }
}

/// The uploads a fixture service has open, for `FixtureServer` and each host of `FixtureHosts`.
final class FixtureUploads: @unchecked Sendable {
    private let lock = NSLock()
    /// By id: the name, the size it said and the bytes written so far.
    private var attachmentUploads: [String: (name: String, size: Int64, written: Int64)] = [:]

    /// A plain name, as the host takes it: not empty or blank, not `.` or `..`, at most 255 bytes, no `/` or `\`, no control character.
    private func plain(_ name: String) -> Bool {
        name.trimmingCharacters(in: .whitespaces).isEmpty == false && name != "." && name != ".." && name.utf8.count <= 255
            && name.unicodeScalars.allSatisfy { $0 != "/" && $0 != "\\" && $0.value >= 0x20 && $0.value != 0x7F }
    }

    /// The reply to an upload request, or nil for one that is not well formed.
    func reply(_ id: Int, _ request: [String: Any], pending: String) -> Data? {
        let files = FileManager.default
        switch request["cmd"] as? String {
        case "beginAttachment":
            guard let name = request["name"] as? String, let size = (request["size"] as? NSNumber)?.int64Value, size >= 0 else { return nil }
            guard plain(name) else { return FixtureServer.refused(id, "attachment.nameInvalid", "The file name is not a plain name") }
            guard size <= attachmentSizeLimit else { return FixtureServer.refused(id, "attachment.tooBig", "The file is too big", ["megabytes": .number(Double(attachmentSizeLimit / 1024 / 1024))]) }
            let upload = UUID().uuidString.lowercased()
            guard (try? files.createDirectory(atPath: pending + "/" + upload + ".part", withIntermediateDirectories: true)) != nil,
                files.createFile(atPath: pending + "/" + upload + ".part/" + name, contents: Data())
            else { return FixtureServer.refused(id, "attachment.writeFailed", "The host could not write the file") }
            lock.withLock { attachmentUploads[upload] = (name, size, 0) }
            return FixtureServer.answer(id, ["attachment": upload])
        case "putAttachmentChunk":
            guard let upload = request["attachment"] as? String, let offset = (request["offset"] as? NSNumber)?.int64Value, let text = request["data"] as? String, let bytes = Data(base64Encoded: text), bytes.isEmpty == false else { return nil }
            guard let open = lock.withLock({ attachmentUploads[upload] }) else { return FixtureServer.refused(id, "attachment.unknown", "There is no upload open with that id") }
            guard offset == open.written else { return FixtureServer.refused(id, "attachment.outOfOrder", "Out of order", ["expected": .number(Double(open.written))]) }
            guard open.written + Int64(bytes.count) <= open.size else { return FixtureServer.refused(id, "attachment.overrun", "The file is longer than it said it was") }
            guard let handle = FileHandle(forWritingAtPath: pending + "/" + upload + ".part/" + open.name) else { return FixtureServer.refused(id, "attachment.writeFailed", "The host could not write the file") }
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            handle.write(bytes)
            let written = open.written + Int64(bytes.count)
            lock.withLock { attachmentUploads[upload]?.written = written }
            return FixtureServer.answer(id, ["received": written])
        case "finishAttachment":
            guard let upload = request["attachment"] as? String else { return nil }
            guard let open = lock.withLock({ attachmentUploads[upload] }) else { return FixtureServer.refused(id, "attachment.unknown", "There is no upload open with that id") }
            guard open.written == open.size else { return FixtureServer.refused(id, "attachment.incomplete", "Not all of the file arrived", ["received": .number(Double(open.written)), "size": .number(Double(open.size))]) }
            guard (try? files.moveItem(atPath: pending + "/" + upload + ".part", toPath: pending + "/" + upload)) != nil else { return FixtureServer.refused(id, "attachment.writeFailed", "The host could not write the file") }
            lock.withLock { _ = attachmentUploads.removeValue(forKey: upload) }
            return FixtureServer.answer(id, ["path": pending + "/" + upload + "/" + open.name])
        case "discardAttachment":
            guard let upload = request["attachment"] as? String, UUID(uuidString: upload) != nil else { return nil }
            lock.withLock { _ = attachmentUploads.removeValue(forKey: upload) }
            for folder in [upload, upload + ".part"] { try? files.removeItem(atPath: pending + "/" + folder) }
            return FixtureServer.answer(id, [String: Any]())
        default:
            return nil
        }
    }
}
