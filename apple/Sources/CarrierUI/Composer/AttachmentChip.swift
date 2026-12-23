import CarrierCore
import SwiftUI

public struct AttachmentChip: View {
    @Environment(\.pieceTheme) private var theme
    private let file: AttachedFile
    private let open: (() -> Void)?
    private let retry: (() -> Void)?
    private let remove: (() -> Void)?
    @State private var hovering = false
    @State private var thumbnail: CGImage?
    @FocusState private var removeFocused: Bool

    public init(file: AttachedFile, open: (() -> Void)? = nil, retry: (() -> Void)? = nil, remove: (() -> Void)? = nil) {
        self.file = file
        self.open = open
        self.retry = retry
        self.remove = remove
    }

    private var tint: Color? {
        switch file.problem {
        case .carrierOwn?: .orange
        case nil: nil
        default: .red
        }
    }

    public var body: some View {
        HStack(spacing: Tokens.Space.s10) {
            if let open {
                Button(action: open) { face }.buttonStyle(.plain)
            } else {
                face.accessibilityElement(children: .combine)
            }
            if let retry, file.problem != nil, file.source != nil {
                IconButton(icon: .refresh, name: Copy.phoneAttachRetry(name: file.name), size: .mini, action: retry).foregroundStyle(.secondary)
            }
            if let remove {
                IconButton(icon: .close, name: Copy.chatAttachmentTakeOut(), size: .mini, action: remove).foregroundStyle(.secondary)
                    .focused($removeFocused)
                    .opacity(hovering || removeFocused || tint != nil ? 1 : 0)
                    .animation(.easeOut(duration: 0.12), value: hovering)
            }
        }
        .padding(.leading, Tokens.Space.s5).padding(.trailing, remove == nil ? Tokens.Space.s12 : Tokens.Space.s8).padding(.vertical, Tokens.Space.s5)
        #if os(macOS)
        .fixedSize(horizontal: true, vertical: false)
        #endif
        .glassSurface(.regular.tint(tint?.opacity(0.3)), flat: tint.map { $0.opacity(0.16) } ?? Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: Tokens.Radius.card))
        .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.card))
        .onHover { hovering = $0 }
        .onTapGesture { open?() }
        .help(file.path)
        .task(id: file.local) { thumbnail = file.kind == .image && file.problem == nil ? await imageThumbnail(at: file.local, maxPixel: 96) : nil }
        .accessibilityElement(children: .contain)
    }

    private var face: some View {
        let line = file.problemText() ?? file.detail()
        return HStack(spacing: Tokens.Space.s10) {
            AttachmentBadge(color) {
                if let thumbnail {
                    Image(decorative: thumbnail, scale: 1).resizable().scaledToFill()
                } else {
                    Glyph(symbol, size: 15, bold: true).foregroundStyle(.white)
                }
                if file.uploading != nil {
                    Color.black.opacity(0.35)
                    ProgressView().controlSize(.small).tint(.white)
                }
            }
            VStack(alignment: .leading, spacing: Tokens.Space.none) {
                Text(Self.shortened(file.name)).scaledFont(12.5, weight: .semibold).lineLimit(1).truncationMode(.middle)
                if line.isEmpty == false { Text(line).scaledFont(11).foregroundStyle(tint ?? .secondary).lineLimit(1) }
            }
        }
        .contentShape(Rectangle())
    }

    private var symbol: AppIcon {
        if file.problem != nil { return .exclamation }
        return switch file.kind {
        case .image: .photo
        case .pdf: .fileDescription
        case .folder: .folder
        case .log: .alignLeft
        case .code: .code
        case .data: .table
        case .archive: .archive
        case .other: .file
        }
    }

    private var color: Color {
        if file.problem != nil { return tint ?? .red }
        return switch file.kind {
        case .image: Color(Tokens.Attachment.image)
        case .pdf: Color(Tokens.Attachment.pdf)
        case .folder: Color(Tokens.Attachment.folder)
        case .log: Color(Tokens.Attachment.log)
        case .code: theme.accent
        case .data: Color(Tokens.Attachment.data)
        case .archive: Color(Tokens.Attachment.archive)
        case .other: Color(Tokens.Attachment.other)
        }
    }

    private static func shortened(_ name: String, limit: Int = 28) -> String {
        guard name.count > limit else { return name }
        let head = (limit - 1) * 2 / 3
        return name.prefix(head) + "…" + name.suffix(limit - 1 - head)
    }
}
