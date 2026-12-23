import Foundation

// Files handed to the chat by dropping them on the message box. The agent reads a file by its path with its own tools, so attaching one is
// putting its path in the message (docs/ explorations: attachments-options): a block of lines after what the person wrote, which the
// conversation reads back to show the files as chips under the bubble. A file is uploaded to the host of the session as soon as it is dropped
// (`AttachmentUploads`), whichever host that is, This Mac included, and the path in the message is the one the host says (`sessions/pending/<id>/<name>`
// there). The host moves each copy still in pending into the session when the message goes, and rewrites its path (src/sessions/attachments.ts).

public enum AttachmentKind: Equatable, Sendable { case image, pdf, folder, log, code, data, archive, other }

public enum AttachmentProblem: Equatable, Sendable {
    case missing
    case tooBig(Int64)
    /// A file of Carrier's own folder (the engine's state and the sessions service's database): not for an agent.
    case carrierOwn
    /// The host did not take it, or could not be reached: its refusal, shown in the language of the moment.
    case refused(Refusal)
    /// The file could not be read on this Mac to be sent.
    case notUploaded
}

/// The copy a host keeps of an uploaded file, until the message that names it is sent: its id (to take it away again) and when it was made (the host sweeps what stays a day).
public struct HostCopy: Equatable, Sendable {
    public let id: String
    public let at: Date

    public init(id: String, at: Date) { (self.id, self.at) = (id, at) }
}

public struct AttachedFile: Equatable, Identifiable, Sendable {
    /// What the chip is known by: it does not change when the file is uploaded and its `path` becomes the host's.
    public internal(set) var id: String
    /// What the message names: the file's own path for a folder, and for a file the path the host said once it was uploaded; until then, where the file is on this Mac.
    public var path: String
    public let kind: AttachmentKind
    /// Bytes of a file; nil for a folder.
    public let size: Int64?
    /// What a folder holds (its first level).
    public let items: Int?
    public var problem: AttachmentProblem?
    /// Where the person dropped it from, for a file that is uploaded: the original on this Mac, which is read again when its copy on the host is gone.
    public var source: String?
    /// Bytes of the file the host has so far, while it is being uploaded; nil otherwise.
    public var uploading: Int64?
    /// The copy the host keeps, once the upload is done.
    public var copy: HostCopy?
    /// Whether `path` is on a host and not on this Mac, so that this Mac cannot read it (the files of a message sent to another host).
    public var onHost = false

    public var name: String { (path as NSString).lastPathComponent }
    /// Where this Mac can read the file, to show it or open it: the original of an uploaded file, or the path itself; nil for a file only a host has.
    public var local: String? { source ?? (onHost ? nil : path) }

    public init(path: String, kind: AttachmentKind, size: Int64? = nil, items: Int? = nil, problem: AttachmentProblem? = nil, id: String? = nil) {
        self.id = id ?? path
        self.path = path
        self.kind = kind
        self.size = size
        self.items = items
        self.problem = problem
    }

    /// "48 KB", "14 items", "Uploading · 40%": under the name.
    public func detail(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        if let items { return Copy.chatAttachmentItems(count: items, bundle: bundle, locale: locale) }
        guard let size else { return "" }
        if let uploading, size > 0 { return Copy.chatAttachmentUploading(percent: Int(min(100, uploading * 100 / size)), bundle: bundle, locale: locale) }
        if uploading != nil { return Copy.chatAttachmentUploading(percent: 0, bundle: bundle, locale: locale) }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }

    /// Why it is not going, in a few words; nil when it goes.
    public func problemText(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        switch problem {
        case .missing?: Copy.chatAttachmentNotFound(bundle: bundle, locale: locale)
        case .tooBig(let bytes)?: Copy.chatAttachmentTooBig(size: ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file), bundle: bundle, locale: locale)
        case .carrierOwn?: Copy.chatAttachmentCarrierOwn(bundle: bundle, locale: locale)
        case .refused(let refusal)?: refusal.shown(bundle: bundle, locale: locale)
        case .notUploaded?: Copy.chatAttachmentUploadFailed(bundle: bundle, locale: locale)
        case nil: nil
        }
    }
}

/// A file this big is not handed over: an agent reading it would fill its context with it.
public let attachmentSizeLimit: Int64 = 25 * 1024 * 1024

private let kinds: [AttachmentKind: Set<String>] = [
    .image: ["png", "jpg", "jpeg", "gif", "webp", "heic", "tiff", "bmp", "svg"],
    .pdf: ["pdf"],
    .log: ["log", "txt", "out", "err"],
    .code: ["swift", "ts", "tsx", "js", "jsx", "mjs", "py", "go", "rs", "rb", "java", "kt", "c", "h", "cpp", "hpp", "sh", "zsh", "sql", "html", "css", "md"],
    .data: ["json", "csv", "tsv", "yaml", "yml", "toml", "xml", "sqlite", "db", "plist"],
    .archive: ["zip", "tar", "gz", "tgz", "bz2", "xz", "7z"],
]

public func attachmentKind(ofExtension ext: String) -> AttachmentKind {
    let lower = ext.lowercased()
    return kinds.first { $0.value.contains(lower) }?.key ?? .other
}

/// What is at `url`, with why it cannot go when it cannot: it is gone, it is too big, or it is inside Carrier's own state.
public func attachedFile(at url: URL, carrierFolder: String, fileManager: FileManager = .default) -> AttachedFile {
    let path = url.standardizedFileURL.path
    var isFolder: ObjCBool = false
    guard fileManager.fileExists(atPath: path, isDirectory: &isFolder) else {
        return AttachedFile(path: path, kind: attachmentKind(ofExtension: url.pathExtension), problem: .missing)
    }
    let places = CarrierPlaces(folder: carrierFolder)
    let own = [places.engine + "/", places.sessionsState + "/"].contains { path.hasPrefix($0) }
    if isFolder.boolValue {
        let items = (try? fileManager.contentsOfDirectory(atPath: path).filter { $0.hasPrefix(".") == false }.count) ?? 0
        return AttachedFile(path: path, kind: .folder, items: items, problem: own ? .carrierOwn : nil)
    }
    let size = ((try? fileManager.attributesOfItem(atPath: path)[.size]) as? NSNumber)?.int64Value ?? 0
    let problem: AttachmentProblem? = own ? .carrierOwn : size > attachmentSizeLimit ? .tooBig(size) : nil
    return AttachedFile(path: path, kind: attachmentKind(ofExtension: url.pathExtension), size: size, problem: problem)
}

/// A picture dragged in as data and nothing else (a screenshot's thumbnail offers only that): written to a folder of its own, named as the Mac
/// names a screenshot, so that it goes as any file does. The caller attaches it (which copies it) and removes the folder.
public func droppedImageFile(_ data: Data, ext: String, now: Date = Date(), fileManager: FileManager = .default) -> URL? {
    let stamp = DateFormatter()
    stamp.locale = Locale(identifier: "en_US_POSIX")
    stamp.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
    let folder = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let file = folder.appendingPathComponent("Image \(stamp.string(from: now)).\(ext)")
    guard (try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true)) != nil, (try? data.write(to: file)) != nil else { return nil }
    return file
}

/// A file of a message that was sent, as a chip: what this Mac can say of it when it is on this Mac's own disk (its size, and whether it is still there), and only its name and kind
/// when the message went to another host, whose disk this Mac cannot see (so it never says "not found" of a file it did not look for).
public func sentFile(at path: String, host: String, carrierFolder: String, fileManager: FileManager = .default) -> AttachedFile {
    if host == ServerChoice.thisMacID { return attachedFile(at: URL(fileURLWithPath: path), carrierFolder: carrierFolder, fileManager: fileManager) }
    var file = AttachedFile(path: path, kind: path.hasSuffix("/") ? .folder : attachmentKind(ofExtension: (path as NSString).pathExtension))
    file.onHost = true
    return file
}

/// The id of the copy at `path` when it is one a host keeps until its message is sent (`sessions/pending/<id>/<name>`), else nil.
public func pendingCopyId(_ path: String) -> String? {
    let parts = path.split(separator: "/")
    guard parts.count >= 4, parts[parts.count - 3] == "pending", parts[parts.count - 4] == "sessions", UUID(uuidString: String(parts[parts.count - 2])) != nil else { return nil }
    return String(parts[parts.count - 2])
}

private let attachmentsHeading = "Attached files:"

/// The message the agent gets: what the person wrote, then a line a file with its path (a folder's ends with a slash). The files that cannot
/// go are left out; without any, the text as it is.
public func messageWithAttachments(_ text: String, files: [AttachedFile]) -> String {
    let going = files.filter { $0.problem == nil && $0.uploading == nil }
    guard going.isEmpty == false else { return text }
    let lines = going.map { "- " + $0.path + ($0.kind == .folder ? "/" : "") }
    return text + "\n\n" + attachmentsHeading + "\n" + lines.joined(separator: "\n")
}

public func joinedMessages(_ first: String, _ second: String) -> String {
    let parts = [splitAttachments(first), splitAttachments(second)]
    let paths = parts.flatMap(\.paths)
    let block = paths.isEmpty ? "" : ([attachmentsHeading] + paths.map { "- " + $0 }).joined(separator: "\n")
    return (parts.map(\.text) + [block]).filter { $0.isEmpty == false }.joined(separator: "\n\n")
}

/// `text` without the lines of its blocks of attached files, wherever they are, and the paths they listed: a message that came back to the
/// box can have more text after its block. A line whose path `isThere` refuses stays as text, under its heading, so nothing of it is lost.
/// What is inside a pasted text or a block of code is not read.
public func extractAttachments(_ text: String, isThere: (String) -> Bool) -> (text: String, paths: [String]) {
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    let fenced = pastedBlocks(in: text).map(\.range) + codeBlocks(in: text).map(\.range)
    // where each line starts, in UTF-16 units
    let starts = lines.reduce(into: [0]) { $0.append($0[$0.count - 1] + $1.utf16.count + 1) }
    var kept: [String] = []
    var paths: [String] = []
    var index = 0
    while index < lines.count {
        let heads = lines[index] == attachmentsHeading && fenced.contains { NSLocationInRange(starts[index], $0) } == false
        let block = heads ? lines[(index + 1)...].prefix { $0.hasPrefix("- /") }.map { String($0.dropFirst(2)) } : []
        let found = block.filter(isThere)
        if found.isEmpty {
            kept.append(lines[index])
            index += 1
            continue
        }
        paths += found
        let left = block.filter { found.contains($0) == false }
        if left.isEmpty {
            if kept.last?.isEmpty == true { kept.removeLast() }
        } else {
            kept += [attachmentsHeading] + left.map { "- " + $0 }
        }
        index += block.count + 1
    }
    return paths.isEmpty ? (text, []) : (kept.joined(separator: "\n"), paths)
}

/// The message as the person wrote it and the paths of the files that came with it; the text itself when it ends with no such block.
public func splitAttachments(_ text: String) -> (text: String, paths: [String]) {
    let marker = "\n\n" + attachmentsHeading + "\n"
    let range = text.range(of: marker, options: .backwards)
    let body: Substring
    let block: Substring
    if let range {
        body = text[..<range.lowerBound]
        block = text[range.upperBound...]
    } else if text.hasPrefix(attachmentsHeading + "\n") {
        body = ""
        block = text.dropFirst(attachmentsHeading.count + 1)
    } else {
        return (text, [])
    }
    let lines = block.split(separator: "\n", omittingEmptySubsequences: false)
    let paths = lines.compactMap { $0.hasPrefix("- /") ? String($0.dropFirst(2)) : nil }
    guard paths.isEmpty == false, paths.count == lines.count else { return (text, []) }
    return (String(body), paths)
}
