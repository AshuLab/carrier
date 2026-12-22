import CarrierCore
import CarrierUI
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
                ForEach(files) { file in AttachmentThumbnail(file: file, remove: { remove(file) }, retry: { retry(file) }) }
            }
            .padding(.horizontal, Tokens.Space.s6)
        }
        .scrollClipDisabled()
    }
}
