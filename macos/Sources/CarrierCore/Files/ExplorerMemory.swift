import Foundation

/// What the app keeps of a session's file explorer between runs (docs/specs/file-explorer.md, "The panel"): whether it is open, the file, its line, the tab, the width the
/// person dragged it to and the folders opened. The history, the filter and the search are not here: they start over. It goes with the session (`OptionsMemory.forget`).
public struct ExplorerMemory: Codable, Equatable, Sendable {
    public var isOpen = false
    public var file: String?
    /// The open item is a folder, whose entries the preview lists (`FileExplorerModel.previewsFolder`), not a file to read.
    public var folder = false
    public var line: Int?
    public var tab: FilePreviewTab?
    public var width: Double?
    /// The width the person dragged the tree to, inside the panel (`explorerTreeWidth`); nil leaves it to the default.
    public var tree: Double?
    /// Sorted, so the same folders are the same record.
    public var expanded: [String] = []

    public init(isOpen: Bool = false, file: String? = nil, folder: Bool = false, line: Int? = nil, tab: FilePreviewTab? = nil, width: Double? = nil, tree: Double? = nil, expanded: [String] = []) {
        (self.isOpen, self.file, self.folder, self.line, self.tab, self.width, self.tree, self.expanded) = (isOpen, file, folder, line, tab, width, tree, expanded)
    }

    /// A record written by another version of the app lacks what that one did not know: each part is read on its own.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        isOpen = try values.decodeIfPresent(Bool.self, forKey: .isOpen) ?? false
        file = try values.decodeIfPresent(String.self, forKey: .file)
        folder = try values.decodeIfPresent(Bool.self, forKey: .folder) ?? false
        line = try values.decodeIfPresent(Int.self, forKey: .line)
        tab = try? values.decodeIfPresent(FilePreviewTab.self, forKey: .tab)
        width = try values.decodeIfPresent(Double.self, forKey: .width)
        tree = try values.decodeIfPresent(Double.self, forKey: .tree)
        expanded = try values.decodeIfPresent([String].self, forKey: .expanded) ?? []
    }
}
