import Foundation

/// Where a session works, as its row says it.
public enum SessionPlace: Equatable {
    case branch(String), baseFolder
    /// A scratch session's own folder.
    case scratchFolder

    /// What a place that is a folder says: "Base folder" or "Scratch folder". A branch is told by its own name, so it has none.
    public func folderWords(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        switch self {
        case .branch: nil
        case .baseFolder: Copy.sessionBaseFolder(bundle: bundle, locale: locale)
        case .scratchFolder: Copy.sessionScratchFolder(bundle: bundle, locale: locale)
        }
    }
}

extension SessionRow {
    /// Where the session works, as every place that tells it reads it: the flag first (a scratch session has no branch and no project), then the worktree's branch, else the base folder.
    public var place: SessionPlace { scratch ? .scratchFolder : branch.map(SessionPlace.branch) ?? .baseFolder }
}
