import CarrierCore
import SwiftUI

public struct AttachmentThumbnail: View {
    private let file: AttachedFile
    private let remove: () -> Void
    private let retry: () -> Void

    @Environment(\.displayScale) private var scale
    @State private var image: CGImage?
    private let side: CGFloat = 64
    private var isPicture: Bool { file.kind == .image }
    private var width: CGFloat { isPicture ? side : 104 }

    public init(file: AttachedFile, remove: @escaping () -> Void, retry: @escaping () -> Void) {
        self.file = file
        self.remove = remove
        self.retry = retry
    }

    public var body: some View {
        ZStack(alignment: .topTrailing) {
            picture
                .frame(width: width, height: side)
                .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
                .padding(.top, Tokens.Space.s10).padding(.trailing, Tokens.Space.s10)
            Button(action: remove) {
                Image(systemName: "xmark").scaledFont(10, weight: .bold).foregroundStyle(.white)
                    .frame(width: 20, height: 20).background(Circle().fill(Color.black.opacity(0.65)))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel(Copy.chatAttachmentRemove(name: file.name))
        }
        .frame(width: width + 10, height: side + 10)
        .task(id: file.local) { image = isPicture ? await imageThumbnail(at: file.local, maxPixel: side * scale) : nil }
    }

    @ViewBuilder private var picture: some View {
        ZStack {
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else if isPicture {
                Rectangle().fill(.fill.tertiary).overlay { Image(systemName: "photo").foregroundStyle(.secondary) }
            } else {
                Rectangle().fill(.fill.tertiary).overlay { fileTile }
            }
            if file.problem != nil {
                Color.black.opacity(0.5)
                if file.source == nil {
                    Color.clear.accessibilityElement().accessibilityLabel(file.name).accessibilityValue(file.problemText() ?? "")
                } else {
                    Button(action: retry) {
                        Image(systemName: "arrow.clockwise").scaledFont(18, weight: .semibold).foregroundStyle(.white).frame(width: width, height: side).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel(Copy.phoneAttachRetry(name: file.name)).accessibilityValue(file.problemText() ?? "")
                }
            } else if file.uploading != nil {
                Color.black.opacity(0.35)
                ProgressView().tint(.white).accessibilityLabel(file.detail())
            }
        }
    }

    private var fileTile: some View {
        VStack(spacing: Tokens.Space.s2) {
            Image(systemName: phoneFileSymbol(file)).scaledFont(20).foregroundStyle(.secondary)
            Text(file.name).font(.caption2.weight(.medium)).lineLimit(1).truncationMode(.middle)
            Text(file.problemText() ?? file.size.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "")
                .font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, Tokens.Space.s6)
    }
}
