import CarrierCore
import SwiftUI
import UniformTypeIdentifiers

/// What goes into the box beside the text: the files dropped on it and the long texts pasted into it.
extension MessageBox {
    /// A long pasted text waits beside the box as a card instead of filling it.
    func keep(_ pasted: String) -> Bool {
        endWalk()
        withAnimation(.smooth(duration: 0.2)) { pastes.append(PastedEntry(text: pasted)) }
        focus.wrappedValue = true
        return true
    }

    var carrier: String { carrierFolder(environment: ProcessInfo.processInfo.environment, home: NSHomeDirectory()) }

    /// What was dragged onto the box: files go as they are; a picture that comes only as data (a screenshot's thumbnail) is written to a file first.
    func drop(_ providers: [NSItemProvider]) -> Bool {
        var taken = false
        for provider in providers {
            // a file of the Mac; a picture dragged from a web page also carries a web address, and goes by the other branch
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                taken = true
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in _ = attach([url]) }
                }
            } else if let type = provider.registeredTypeIdentifiers.compactMap({ UTType($0) }).first(where: { $0.conforms(to: .image) }) {
                taken = true
                provider.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, error in
                    guard let data, let file = droppedImageFile(data, ext: type.preferredFilenameExtension ?? "png") else {
                        NSLog("Carrier: a dropped picture could not be read: %@", String(describing: error))
                        return
                    }
                    // the file goes up from the folder it was written to, which is removed once it has
                    Task { @MainActor in _ = attach([file], then: { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }) }
                }
            }
        }
        return taken
    }

    /// Dropped files become chips, the ones already there kept once, and each goes to the host of the session at once (`AttachmentUploads`), so the message keeps its file when the original is moved or deleted.
    /// A folder is no upload, only its path: a host that is not This Mac cannot read it, so it is refused in words.
    func attach(_ urls: [URL]) -> Bool { attach(urls, then: nil) }

    func attach(_ urls: [URL], then cleanup: (@Sendable () -> Void)?) -> Bool {
        var urls = urls.filter(\.isFileURL)
        if let refusal = folderRefusal, urls.contains(where: \.isFolder) {
            attachNotice = refusal
            urls.removeAll(where: \.isFolder)
            if urls.isEmpty {
                cleanup?()
                return true
            }
        }
        endWalk()
        var taken = false
        withAnimation(.smooth(duration: 0.2)) { taken = uploads.attach(urls, cleanup: cleanup) }
        guard taken else {
            cleanup?()
            return false
        }
        focus.wrappedValue = true
        return true
    }

    func discard(_ file: AttachedFile) {
        endWalk()
        withAnimation(.smooth(duration: 0.2)) { uploads.remove(file) }
    }
}

private extension URL {
    var isFolder: Bool { (try? resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
}
