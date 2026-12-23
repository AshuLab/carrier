import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

struct SentAttachments: View {
    let paths: [String]
    let host: String
    @State private var files: [AttachedFile] = []
    @State private var previewing: AttachedFile?

    var body: some View {
        FlowLayout(spacing: Tokens.Space.s8) {
            ForEach(files) { file in AttachmentChip(file: file, open: file.opening { previewing = file }) }
        }
        .attachmentPreview(of: files, showing: $previewing)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .task(id: paths) {
            let folder = carrierFolder(environment: ProcessInfo.processInfo.environment, home: NSHomeDirectory())
            files = paths.map { sentFile(at: $0, host: host, carrierFolder: folder) }
        }
    }
}

extension AttachedFile {
    var canPreview: Bool { problem == nil && kind != .folder && local != nil }

    func opening(preview: @escaping () -> Void) -> (() -> Void)? {
        if canPreview { return preview }
        return local.map { path in { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) } }
    }
}

extension View {
    func attachmentPreview(of files: [AttachedFile], showing: Binding<AttachedFile?>) -> some View {
        sheet(item: showing) { start in AttachmentPreview(files: files.filter(\.canPreview), start: start).themed() }
    }
}
