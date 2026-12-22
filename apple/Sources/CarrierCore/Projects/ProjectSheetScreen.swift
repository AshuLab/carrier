// The screens of the sheet that chooses where to work: the list, the form of New project… and the folder browser, with what each is deep and where Back returns.

/// A browse in progress: what it is for, and the model that reads the host's folders for it. Two browses are the same when their model is.
public struct FolderBrowsing: Hashable {
    public let purpose: FolderBrowserPurpose
    public let model: FolderBrowserModel

    public init(purpose: FolderBrowserPurpose, model: FolderBrowserModel) {
        self.purpose = purpose
        self.model = model
    }

    /// Why the chosen folder cannot be taken, in words; nil when it can or there is none.
    @MainActor public func refusal(carrierFolder: String) -> String? {
        model.chosen == nil ? nil : purpose.refusal(of: model.selected, carrierFolder: carrierFolder)
    }

    public static func == (left: FolderBrowsing, right: FolderBrowsing) -> Bool { left.model === right.model }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(model)) }
}

public enum ProjectSheetScreen: PushScreen {
    case list
    case newProject
    case folders(FolderBrowsing)

    /// The screen Back and Escape return to; nil for the list, which is the root. The folder chosen for a new project goes back to its form.
    public var parent: ProjectSheetScreen? {
        switch self {
        case .list: nil
        case .newProject: .list
        case .folders(let browsing): browsing.purpose == .newProjectParent ? .newProject : .list
        }
    }

    public var depth: Int { parent.map { $0.depth + 1 } ?? 0 }
}
