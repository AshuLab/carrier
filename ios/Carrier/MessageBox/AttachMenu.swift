import CarrierCore
import CarrierUI
import ImageIO
import PhotosUI
import SwiftUI

/// The `+` of the chat's box: a native menu of Take photo (hidden where there is no camera), Photo library and Screenshots.
/// The two lists are the system's own picker (`PhotosPicker`, which runs outside the app: no Photos permission is asked), the second opened on its Screenshots filter; the camera is asked for when Take photo is used.
/// What is picked comes out as the bytes of a picture, which `AttachmentUploads.attachPhoto` scales and sends.
struct AttachButton: View {
    let attach: (Data) -> Void

    @State private var library = false
    @State private var screenshots = false
    @State private var camera = false
    @State private var picked: [PhotosPickerItem] = []

    var body: some View {
        Menu {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button(Copy.phoneAttachTakePhoto(), systemImage: "camera") { camera = true }
            }
            Button(Copy.phoneAttachPhotoLibrary(), systemImage: "photo.on.rectangle") { library = true }
            Button(Copy.phoneAttachScreenshots(), systemImage: "camera.viewfinder") { screenshots = true }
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
        .background { Color.clear.photosPicker(isPresented: $library, selection: $picked, maxSelectionCount: 5, matching: .images) }
        .background { Color.clear.photosPicker(isPresented: $screenshots, selection: $picked, maxSelectionCount: 5, matching: .screenshots) }
        .fullScreenCover(isPresented: $camera) {
            CameraPicker { image in if let data = image.jpegData(compressionQuality: 0.95) { attach(data) } }.ignoresSafeArea()
        }
        .onChange(of: picked) { _, items in
            guard items.isEmpty == false else { return }
            picked = []
            Task {
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self) { attach(data) }
                }
            }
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

/// The row of pictures inside the box, above the field: each a thumbnail with an ✕, a spinner while it goes up, and a failed one that says so and goes again when tapped.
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

    var body: some View {
        ZStack(alignment: .topTrailing) {
            picture
                .frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.top, 10).padding(.trailing, 10)
            Button(action: remove) {
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 20, height: 20).background(Circle().fill(Color.black.opacity(0.65)))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel(Copy.chatAttachmentRemove(name: file.name))
        }
        .frame(width: side + 10, height: side + 10)
        .task(id: file.local) { image = await thumbnail(of: file.local, side: side * scale) }
    }

    @ViewBuilder private var picture: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Color(.tertiarySystemFill).overlay { Image(systemName: "photo").foregroundStyle(.secondary) }
            }
            if file.problem != nil {
                Color.black.opacity(0.5)
                Button(action: retry) {
                    Image(systemName: "arrow.clockwise").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white).frame(width: side, height: side).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(Copy.phoneAttachRetry(name: file.name)).accessibilityValue(file.problemText() ?? "")
            } else if file.uploading != nil {
                Color.black.opacity(0.35)
                ProgressView().tint(.white).accessibilityLabel(file.detail())
            }
        }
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
