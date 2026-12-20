import Foundation
import ImageIO
import UniformTypeIdentifiers

// What the iPhone's message box adds to the files of a message: pictures from the camera or the photo library, scaled before they go, videos and any file of the Files app as they are, and the rule of when the box may send.
// The files, their uploads and the message that names them are the Mac's (`Attachments.swift`, `AttachmentUploads.swift`).

/// A picture is not sent bigger than this on its long side: a phone's photo is 4000 pixels or more, which an agent does not need.
public let photoLongSide = 2048

/// `data` (any picture the system reads) as a JPEG whose long side is at most `longSide`, turned the way it is meant to be seen; nil when it is no picture.
public func scaledJPEG(_ data: Data, longSide: Int = photoLongSide, quality: Double = 0.8) -> Data? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: longSide]
    guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
    let out = NSMutableData()
    guard let target = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
    CGImageDestinationAddImage(target, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
    return CGImageDestinationFinalize(target) ? out as Data : nil
}

/// Whether the box may send: something is to go (text or a file), every file is up, and none is left in a failed state (the person retries it or takes it out; it is never dropped silently).
public func phoneBoxCanSend(text: String, files: [AttachedFile]) -> Bool {
    (text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false || files.isEmpty == false)
        && files.allSatisfy { $0.uploading == nil && $0.problem == nil }
}

/// What became of a file the person chose in the Files app.
public enum ChosenFile: Equatable, Sendable {
    /// Copied into a folder of its own in the temporary folder: it is the app's, so it is read while it goes up and deleted when its chip is taken out.
    case copied(URL)
    /// Over `attachmentSizeLimit`: not copied, because it would not be sent.
    case tooBig(name: String, size: Int64)
    /// A folder or a package (a bundle that looks like one file): only files go.
    case folder(name: String)
    case unreadable(name: String)
}

/// Copies `file` into a folder of its own in the temporary folder, under its own name, and answers the copy: the file the system picker hands over is only readable while the app holds its access.
public func copyToTemporaryFolder(_ file: URL, fileManager: FileManager = .default) throws -> URL {
    let folder = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
    let copy = folder.appendingPathComponent(file.lastPathComponent)
    do {
        try fileManager.copyItem(at: file, to: copy)
    } catch {
        try? fileManager.removeItem(at: folder)
        throw error
    }
    return copy
}

/// A file the system's document picker handed over: its access is opened while it is looked at and copied, and closed after. The copy is made by the system (no memory of the file's size is used).
public func chooseFile(_ url: URL, limit: Int64 = attachmentSizeLimit, fileManager: FileManager = .default) -> ChosenFile {
    let opened = url.startAccessingSecurityScopedResource()
    defer { if opened { url.stopAccessingSecurityScopedResource() } }
    let name = url.lastPathComponent
    guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .fileSizeKey]) else { return .unreadable(name: name) }
    if values.isDirectory == true || values.isPackage == true { return .folder(name: name) }
    let size = Int64(values.fileSize ?? 0)
    if size > limit { return .tooBig(name: name, size: size) }
    guard let copy = try? copyToTemporaryFolder(url, fileManager: fileManager) else { return .unreadable(name: name) }
    return .copied(copy)
}

/// The symbol of a file's thumbnail in the box when it is no picture: by what it is, a video by the type its name says.
public func phoneFileSymbol(_ file: AttachedFile) -> String {
    if UTType(filenameExtension: (file.name as NSString).pathExtension)?.conforms(to: .movie) == true { return "film" }
    return switch file.kind {
    case .image: "photo"
    case .pdf: "doc.richtext"
    case .archive: "doc.zipper"
    case .code: "chevron.left.forwardslash.chevron.right"
    case .data, .log: "doc.text"
    case .folder: "folder"
    case .other: "doc"
    }
}

extension AttachmentUploads {
    /// Files of the Files app: each is copied off the main thread and attached as a dropped file is. A file too big for the host is a chip that says so (nothing is copied or sent), and a folder or a file that cannot be read
    /// is not attached: the answer is what to tell the person about those, in their language.
    @discardableResult public func attachChosen(_ urls: [URL]) async -> [String] {
        let chosen = await Task.detached { urls.map { chooseFile($0) } }.value
        var told: [String] = []
        for file in chosen {
            switch file {
            case .copied(let copy): attach([copy])
            case .tooBig(let name, let size): attachRefused(name: name, size: size)
            case .folder(let name): told.append(Copy.phoneAttachRejectedFolder(name: name))
            case .unreadable(let name): told.append(Copy.phoneAttachRejectedUnreadable(name: name))
            }
        }
        return told
    }

    /// A failed chip goes again from where it came from.
    public func retry(_ file: AttachedFile) {
        guard file.problem != nil, let source = file.source else { return }
        begin(id: file.id, from: URL(fileURLWithPath: source))
    }

    /// A picture picked or taken on the phone: scaled to JPEG off the main thread, written to a file of its own and attached as a dropped file is. False when it is no picture.
    @discardableResult public func attachPhoto(_ data: Data) async -> Bool {
        let file = await Task.detached { scaledJPEG(data).flatMap { droppedImageFile($0, ext: "jpg") } }.value
        guard let file else { return false }
        return attach([file])
    }
}

extension ConversationModel {
    public var canSendDraft: Bool { phoneBoxCanSend(text: draft, files: files) }

    /// The send button: the files go as paths under what is typed (as the Mac's box does) and leave the box; a copy the host may have swept is uploaded again first, which the send waits for.
    public func submitDraft(whileWorking: WhileWorking = .queue) async {
        if files.isEmpty == false {
            guard canSendDraft, uploads.refreshStale() == false else { return }
            draft = messageWithAttachments(draft.trimmingCharacters(in: .whitespacesAndNewlines), files: files).trimmingCharacters(in: .whitespacesAndNewlines)
            files = []
        }
        await submit(whileWorking: whileWorking)
    }
}
