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
                    Task { @MainActor in
                        _ = attach([file])
                        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
                    }
                }
            }
        }
        return taken
    }

    /// Dropped files become chips, the ones already there kept once. Only what is a file of the Mac counts, and each is copied into Carrier's own
    /// folder at once, so the message keeps its file when the original is moved or deleted.
    func attach(_ urls: [URL]) -> Bool {
        let fresh = urls.filter(\.isFileURL).filter { url in attachments.contains { $0.source == url.standardizedFileURL.path } == false }.map { attachedCopy(of: $0, carrierFolder: carrier) }
        guard fresh.isEmpty == false else { return false }
        endWalk()
        withAnimation(.smooth(duration: 0.2)) { attachments += fresh }
        focus.wrappedValue = true
        return true
    }

    func discard(_ file: AttachedFile) {
        endWalk()
        withAnimation(.smooth(duration: 0.2)) { attachments.removeAll { $0.id == file.id } }
        discardAttachment(file, carrierFolder: carrier)
    }

    /// What the box says while files are over it.
    var dropVeil: some View {
        VStack(spacing: Tokens.Space.s3) {
            Text(Copy.chatDropToAttach()).scaledFont(14, weight: .semibold)
            Text(Copy.chatDropDetail()).scaledFont(12).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.panel).fill(.tint.opacity(0.16)))
        .glassSurface(material: .ultraThinMaterial, flat: .clear, in: RoundedRectangle(cornerRadius: Tokens.Radius.panel))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.panel).strokeBorder(.tint, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])))
        .allowsHitTesting(false)
        .transition(.opacity)
    }
}
