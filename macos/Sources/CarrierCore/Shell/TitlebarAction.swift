/// What a double click on the window's title bar does, from the Mac's own setting (System Settings > Desktop & Dock > "Double-click a window's title bar to",
/// the global default `AppleActionOnDoubleClick`). The header is not a title bar to the system, so it asks and does the same.
public enum TitlebarAction: Equatable, Sendable {
    case zoom, minimize, nothing

    /// `setting` is the default's value: "Maximize" (also what the Mac does with none set, and with a value it does not know), "Minimize" or "None".
    public init(setting: String?) {
        switch setting {
        case "Minimize": self = .minimize
        case "None": self = .nothing
        default: self = .zoom
        }
    }
}
