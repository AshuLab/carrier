import Foundation

/// The icon a person gave a terminal or a terminal group, in the shape `projects.json` uses: a built-in `mark` (an `AppIcon` name) or an uploaded
/// `image` (a file in `app/terminal-icons/`). Both are plain text, so a hand-edited file always decodes and `content` says what can be trusted.
/// A terminal or group with none is on Auto: the process icon for a terminal, the colour square for a group.
public struct TerminalIconChoice: Equatable, Codable, Sendable {
    public var mark: String?
    public var image: String?

    public init(mark: AppIcon) { self.mark = mark.rawValue }
    public init(image: String) { self.image = image }

    public enum Content: Equatable, Sendable {
        case mark(AppIcon)
        case image(String)
    }

    /// What it draws: the uploaded image when its file name is a plain one (it is never opened outside the icons folder), else a built-in mark the
    /// picker offers, else nothing, which is Auto.
    public var content: Content? {
        if let image, ProjectIconStore.isPlainFileName(image) { return .image(image) }
        if let mark, let icon = AppIcon(rawValue: mark), projectIconMarks.contains(icon) { return .mark(icon) }
        return nil
    }

    /// The choice with only what `content` trusts, or nil when none of it is.
    var sanitised: TerminalIconChoice? {
        switch content {
        case .image(let name): TerminalIconChoice(image: name)
        case .mark(let icon): TerminalIconChoice(mark: icon)
        case nil: nil
        }
    }
}

/// What a terminal's row wears: its colour (the group's when it is in one) and its own icon, nil for Auto.
public struct TerminalLook: Equatable, Sendable {
    public var color: ProjectColor?
    public var icon: TerminalIconChoice.Content?

    public init(color: ProjectColor? = nil, icon: TerminalIconChoice.Content? = nil) {
        self.color = color
        self.icon = icon
    }
}

/// What a Change Icon & Color… picker changes: one terminal or one terminal group.
public enum TerminalIconTarget: Hashable, Sendable {
    case terminal(UUID)
    case group(UUID)
}
