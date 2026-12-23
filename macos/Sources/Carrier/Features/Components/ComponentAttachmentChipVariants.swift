#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

struct ComponentAttachmentChipVariants: View {
    var body: some View {
        ComponentSection("1 · in the box") {
            ComponentSample("remove:") { AttachmentChip(file: file("md"), remove: {}) }
            ComponentSample("uploading") { AttachmentChip(file: uploading, remove: {}) }
            ComponentSample("failed, retry:") { AttachmentChip(file: problem(.notUploaded), retry: {}, remove: {}) }
            ComponentSample("warning") { AttachmentChip(file: problem(.carrierOwn), remove: {}) }
        }
        ComponentSection("2 · sent") {
            ComponentSample("open:") { AttachmentChip(file: file("pdf"), open: {}) }
            ComponentSample("another host: no size") { AttachmentChip(file: AttachedFile(path: "/sample/\(sample(.value)).log", kind: .log)) }
        }
        ComponentSection("3 · iPhone thumbnail") {
            ComponentSample("AttachmentThumbnail") { AttachmentThumbnail(file: file("zip"), remove: {}, retry: {}) }
            ComponentSample("failed") { AttachmentThumbnail(file: problem(.notUploaded), remove: {}, retry: {}) }
        }
    }

    private func file(_ ext: String) -> AttachedFile {
        var file = AttachedFile(path: "/sample/\(sample(.value)).\(ext)", kind: attachmentKind(ofExtension: ext), size: 48_000)
        file.source = file.path
        return file
    }

    private var uploading: AttachedFile {
        var file = file("csv")
        file.uploading = 19_000
        return file
    }

    private func problem(_ problem: AttachmentProblem) -> AttachedFile {
        var file = file("json")
        file.problem = problem
        return file
    }
}
#endif
