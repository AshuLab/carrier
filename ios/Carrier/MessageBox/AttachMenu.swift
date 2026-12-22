import CarrierCore
import CarrierUI
import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The `+` of the chat's box: a native menu of Take photo (hidden where there is no camera), Photo library, Screenshots and Files.
/// The two lists are the system's own picker (`PhotosPicker`, which runs outside the app: no Photos permission is asked), the second opened on its Screenshots filter, and Files is the system's document picker; the camera is asked for when Take photo is used.
/// A picture comes out as bytes, which `AttachmentUploads.attachPhoto` scales and sends; a video of the library is copied as it is (no re-encoding) to a file and goes as any file does; the Files app's choices go to `attachChosen`.
struct AttachButton: View {
    let attach: (Data) -> Void
    let attachFile: (URL) -> Void
    /// The files of the Files app, to be copied and attached; answers what to tell the person (a folder, a file that cannot be read).
    let attachChosen: ([URL]) async -> [String]

    @State private var library = false
    @State private var screenshots = false
    @State private var camera = false
    @State private var files = false
    @State private var picked: [PhotosPickerItem] = []
    @State private var told: [String] = []

    var body: some View {
        Menu {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button(Copy.phoneAttachTakePhoto(), systemImage: "camera") { camera = true }
            }
            Button(Copy.phoneAttachPhotoLibrary(), systemImage: "photo.on.rectangle") { library = true }
            Button(Copy.phoneAttachScreenshots(), systemImage: "camera.viewfinder") { screenshots = true }
            Button(Copy.phoneAttachFiles(), systemImage: "folder") { files = true }
        } label: {
            Image(systemName: "plus").font(.system(size: 17, weight: .semibold)).foregroundStyle(.primary)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color.primary.opacity(0.08)))
                // 44 pt to the finger
                .frame(width: 44, height: 44).contentShape(Circle())
        }
        .tint(.primary)
        .accessibilityLabel(Copy.phoneAttach())
        // one picker each: two on the same view would fight for the sheet
        .background { Color.clear.photosPicker(isPresented: $library, selection: $picked, maxSelectionCount: 5, matching: .any(of: [.images, .videos])) }
        .background { Color.clear.photosPicker(isPresented: $screenshots, selection: $picked, maxSelectionCount: 5, matching: .screenshots) }
        .fullScreenCover(isPresented: $camera) {
            CameraPicker { image in if let data = image.jpegData(compressionQuality: 0.95) { attach(data) } }.ignoresSafeArea()
        }
        .fileImporter(isPresented: $files, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            Task { told = await attachChosen(urls) }
        }
        .alert(Copy.phoneAttachRejectedTitle(), isPresented: Binding(get: { told.isEmpty == false }, set: { if $0 == false { told = [] } })) {
            Button(Copy.phoneRefusalOk(), role: .cancel) {}
        } message: {
            Text(told.joined(separator: "\n"))
        }
        .onChange(of: picked) { _, items in
            guard items.isEmpty == false else { return }
            picked = []
            Task {
                for item in items {
                    if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
                        if let movie = try? await item.loadTransferable(type: PickedMovie.self) { attachFile(movie.url) }
                    } else if let data = try? await item.loadTransferable(type: Data.self) {
                        attach(data)
                    }
                }
            }
        }
    }
}

/// A video of the photo library, copied as it is to a folder of its own in the temporary folder: the file the system hands over is deleted when the closure ends.
// shortcut: the copy is made before the size is looked at (a 2 GB video is copied, then shown as too big), because the library offers no size before the transfer; when it matters, read the size of `received.file` first.
private struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { SentTransferredFile($0.url) } importing: { received in
            PickedMovie(url: try copyToTemporaryFolder(received.file))
        }
    }
}

/// The system camera for one photo.
private struct CameraPicker: UIViewControllerRepresentable {
    let taken: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.taken(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

/// The row of files inside the box, above the field: a thumbnail for a picture and a tile with its name and size for any other file, each with an ✕, a spinner while it goes up, and a failed one that says so and goes again when tapped.
struct AttachmentTray: View {
    let files: [AttachedFile]
    let remove: (AttachedFile) -> Void
    let retry: (AttachedFile) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Space.s4) {
                ForEach(files) { file in AttachmentThumb(file: file, remove: { remove(file) }, retry: { retry(file) }) }
            }
            .padding(.horizontal, Tokens.Space.s6)
        }
        .scrollClipDisabled()
    }
}

private struct AttachmentThumb: View {
    let file: AttachedFile
    let remove: () -> Void
    let retry: () -> Void

    @Environment(\.displayScale) private var scale
    @State private var image: UIImage?
    private let side: CGFloat = 64
    /// A picture is a square; any other file is a tile with its name and size, wider.
    private var isPicture: Bool { file.kind == .image }
    private var width: CGFloat { isPicture ? side : 104 }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            picture
                .frame(width: width, height: side)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.top, 10).padding(.trailing, 10)
            Button(action: remove) {
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 20, height: 20).background(Circle().fill(Color.black.opacity(0.65)))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel(Copy.chatAttachmentRemove(name: file.name))
        }
        .frame(width: width + 10, height: side + 10)
        .task(id: file.local) { image = isPicture ? await thumbnail(of: file.local, side: side * scale) : nil }
    }

    @ViewBuilder private var picture: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if isPicture {
                Color(.tertiarySystemFill).overlay { Image(systemName: "photo").foregroundStyle(.secondary) }
            } else {
                Color(.tertiarySystemFill).overlay { fileTile }
            }
            if file.problem != nil {
                Color.black.opacity(0.5)
                if file.source == nil {
                    // nothing to send again (too big, gone): dimmed, the reason is on the tile, and the cross takes it out
                    Color.clear.accessibilityElement().accessibilityLabel(file.name).accessibilityValue(file.problemText() ?? "")
                } else {
                    Button(action: retry) {
                        Image(systemName: "arrow.clockwise").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white).frame(width: width, height: side).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel(Copy.phoneAttachRetry(name: file.name)).accessibilityValue(file.problemText() ?? "")
                }
            } else if file.uploading != nil {
                Color.black.opacity(0.35)
                ProgressView().tint(.white).accessibilityLabel(file.detail())
            }
        }
    }

    /// A file that is no picture: its symbol, its name cut in the middle (the end says what it is) and its size, or why it does not go.
    private var fileTile: some View {
        VStack(spacing: 2) {
            Image(systemName: phoneFileSymbol(file)).font(.system(size: 20)).foregroundStyle(.secondary)
            Text(file.name).font(.caption2.weight(.medium)).lineLimit(1).truncationMode(.middle)
            Text(file.problemText() ?? file.size.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "")
                .font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 6)
    }

    /// What the file is, scaled to the size it is drawn at, read off the main thread.
    private func thumbnail(of path: String?, side: CGFloat) async -> UIImage? {
        guard let path else { return nil }
        return await Task.detached {
            guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: side]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
        }.value
    }
}
