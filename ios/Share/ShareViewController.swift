import CarrierCore
import CarrierUI
import LocalAuthentication
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// What the system opens when the person picks Carrier in the share sheet: a process of its own, with no app behind it.
@objc(ShareViewController) final class ShareViewController: UIViewController {
    private let access = ShareAccessStore().read()
    private lazy var model = ShareModel(access ?? ShareAccess(hosts: [], asksPerson: false))
    private var content: UIView?
    private var asked = false

    override func viewDidLoad() {
        super.viewDidLoad()
        let host = UIHostingController(rootView: ShareSheet(model: model, close: { [weak self] in self?.close(sent: $0) }, remove: { [weak self] in self?.remove($0) }).themed())
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        // nothing of the sessions is drawn or read before the person is known
        host.view.isHidden = true
        content = host.view
    }

    /// The system asks for the face only over a view that is on screen.
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard let content, content.isHidden, asked == false else { return }
        asked = true
        Task {
            if access?.asksPerson == true { guard await isPerson() else { return close(sent: false) } }
            content.isHidden = false
            async let files: Void = attach()
            await model.read()
            await files
        }
    }

    /// With no passcode the device cannot ask, and the app does not lock either.
    private func isPerson() async -> Bool {
        do {
            return try await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: Copy.phoneShareReason())
        } catch {
            return (error as? LAError)?.code == .passcodeNotSet
        }
    }

    private func attach() async {
        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        for provider in items.flatMap({ $0.attachments ?? [] }) { model.files.append(await SharedFile.read(provider)) }
        model.attaching = false
    }

    /// Takes a file out of the message, and its copy, which is alone in a folder of this process, with it.
    private func remove(_ file: AttachedFile) {
        model.files.removeAll { $0.id == file.id }
        guard file.problem != .missing else { return }
        try? FileManager.default.removeItem(atPath: (file.path as NSString).deletingLastPathComponent)
    }

    private func close(sent: Bool) {
        model.files.forEach(remove)
        if sent { extensionContext?.completeRequest(returningItems: nil) } else { extensionContext?.cancelRequest(withError: CocoaError(.userCancelled)) }
    }
}

/// One thing the other app shares, as a file of this process: a picture scaled as the message box does, anything else copied as it is.
@MainActor private enum SharedFile {
    static func read(_ provider: NSItemProvider) async -> AttachedFile {
        let copy = provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) ? await picture(provider) : await file(provider)
        guard let copy else {
            return AttachedFile(path: provider.suggestedName ?? "", kind: .other, problem: .missing, id: UUID().uuidString)
        }
        return attachedFile(at: copy, carrierFolder: CarrierPlaces(folder: URL.applicationSupportDirectory.path).folder)
    }

    /// The item and not its data: the screenshot editor hands over a `UIImage`, other apps a file or bytes.
    private static func picture(_ provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { done in
            provider.loadItem(forTypeIdentifier: UTType.image.identifier) { item, _ in
                let data: Data? = switch item {
                case let url as URL: try? Data(contentsOf: url)
                case let image as UIImage: image.pngData()
                default: item as? Data
                }
                done.resume(returning: data.flatMap { scaledJPEG($0) }.flatMap { droppedImageFile($0, ext: "jpg") })
            }
        }
    }

    private static func file(_ provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { done in
            _ = provider.loadFileRepresentation(forTypeIdentifier: UTType.data.identifier) { url, _ in done.resume(returning: url.flatMap { try? copyToTemporaryFolder($0) }) }
        }
    }
}
