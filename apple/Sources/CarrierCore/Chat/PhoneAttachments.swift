import Foundation
import ImageIO
import UniformTypeIdentifiers

// What the iPhone's message box adds to the files of a message: pictures from the camera or the photo library, scaled before they go, and the rule of when the box may send.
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

extension AttachmentUploads {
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
