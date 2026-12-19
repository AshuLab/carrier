#if os(macOS) // macOS only: it draws `FileIconView`, the file explorer's, which stays on the Mac
import CarrierCore
import SwiftUI

/// The entries of one folder as a table: icon and name, size and when it changed, folders first as the host sends them. A click opens an entry. The columns that do not fit
/// go, the last first, so the name is always whole before anything else.
public struct FileList: View {
    let entries: [SessionEntry]
    let open: (SessionEntry) -> Void

    public init(entries: [SessionEntry], open: @escaping (SessionEntry) -> Void) { (self.entries, self.open) = (entries, open) }

    fileprivate static let sizeWidth: CGFloat = 64
    fileprivate static let modifiedWidth: CGFloat = 104

    public var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Tokens.Space.s1) {
                ViewThatFits(in: .horizontal) {
                    header(size: true, modified: true)
                    header(size: true, modified: false)
                    header(size: false, modified: false)
                }
                ForEach(entries, id: \.name) { entry in
                    FileListRow(entry: entry) { open(entry) }
                }
            }
            .padding(Tokens.Space.s6)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Copy.explorerTree())
    }

    private func header(size: Bool, modified: Bool) -> some View {
        HStack(spacing: Tokens.Space.s8) {
            Text(Copy.explorerListName()).frame(maxWidth: .infinity, alignment: .leading)
            if size { Text(Copy.explorerListSize()).frame(width: Self.sizeWidth, alignment: .trailing) }
            if modified { Text(Copy.explorerListModified()).frame(width: Self.modifiedWidth, alignment: .leading) }
        }
        .scaledFont(11, weight: .medium).foregroundStyle(.secondary)
        .padding(.horizontal, Tokens.Space.s8).padding(.vertical, Tokens.Space.s4)
        .accessibilityHidden(true)
    }
}

private struct FileListRow: View {
    let entry: SessionEntry
    let click: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: click) {
            ViewThatFits(in: .horizontal) {
                line(size: true, modified: true)
                line(size: true, modified: false)
                line(size: false, modified: false)
            }
            .padding(.horizontal, Tokens.Space.s8).padding(.vertical, Tokens.Space.s5)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.small).fill(Color.primary.opacity(hovered ? 0.06 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onPointerOver { hovered = $0 }
        .animation(.easeOut(duration: 0.12), value: hovered)
        .tooltip(entry.name)
        .accessibilityLabel(entry.name)
        .accessibilityValue(spoken)
    }

    private func line(size: Bool, modified: Bool) -> some View {
        HStack(spacing: Tokens.Space.s8) {
            HStack(spacing: Tokens.Space.s6) {
                FileIconView(path: entry.opens ? entry.name + "/" : entry.name, size: 16).frame(width: 16)
                Text(entry.name).scaledFont(12).lineLimit(1).truncationMode(.middle)
                    .foregroundStyle(entry.ignored ? .secondary : .primary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if size {
                // a folder's size is its directory's, which says nothing
                Text(entry.opens ? "" : Int64(entry.size).formatted(.byteCount(style: .file))).scaledFont(11).foregroundStyle(.secondary).lineLimit(1)
                    .frame(width: FileList.sizeWidth, alignment: .trailing)
            }
            if modified {
                Text(Date(timeIntervalSince1970: Double(entry.modifiedAt) / 1000).formatted(date: .abbreviated, time: .omitted)).scaledFont(11).foregroundStyle(.secondary).lineLimit(1)
                    .frame(width: FileList.modifiedWidth, alignment: .leading)
            }
        }
    }

    private var spoken: String {
        switch entry.kind {
        case .folder: Copy.explorerListFolder()
        case .link: entry.opens ? Copy.explorerListFolder() : Copy.explorerListLink()
        case .file: Copy.explorerListFile()
        }
    }
}
#endif
