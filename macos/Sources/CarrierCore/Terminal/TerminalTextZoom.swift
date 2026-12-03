import Foundation

/// ⌘+, ⌘- and ⌘0 on a terminal pane: the size the pane's text has after one of them.
/// The size is the pane's own and lives only as long as the pane; it never changes the Settings preference.
public enum TerminalTextZoom: Sendable, Equatable {
    case bigger
    case smaller
    /// Back to the preference's size.
    case actual

    /// One step, in points.
    public static let step: Double = 1

    /// The pane's size after this step from `current` (its own size, or the preference's while it has none), kept inside the range of the preference.
    /// `nil` is no size of its own: the pane follows the preference again.
    public func size(from current: Double) -> Double? {
        switch self {
        case .bigger: TerminalSettings.clampFontSize(current + Self.step)
        case .smaller: TerminalSettings.clampFontSize(current - Self.step)
        case .actual: nil
        }
    }

    /// Like `size(from:)`, but a step that lands on the preference's own size is no size of its own either (`nil`), so the pane follows the preference again.
    public func size(from current: Double, preference: Double) -> Double? {
        guard let size = size(from: current), size != preference else { return nil }
        return size
    }
}
