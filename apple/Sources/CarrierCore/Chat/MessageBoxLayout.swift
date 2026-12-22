import Foundation

/// Whether the phone's chat message box is on two rows (the field on top, the controls under it) or on one.
/// It goes to two once the text wraps or holds a newline, and stays there until the text is empty: the one-row field is narrower than the two-row one, so without that the same words would flip between the two.
/// At the accessibility text sizes there is no room for one row, so it is always two.
public func messageBoxExpanded(was: Bool, text: String, wraps: Bool, largeText: Bool) -> Bool {
    if largeText { return true }
    if text.isEmpty { return false }
    return was || wraps || text.contains("\n")
}
