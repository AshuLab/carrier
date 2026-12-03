import Foundation

/// The fonts a pane tries, in order, for a character its font lacks (Settings › Terminal › Text › Fallback fonts), as the preference keeps them.
/// The default is the terminal package's (`TerminalConfiguration.Appearance.fallbackFonts`, which `TerminalDefaultsTests` compares).
/// The list is the family names with a comma between: no font at all is the empty text, which is saved (an unset preference is the default list, not an empty one),
/// so a family whose name has a comma cannot be listed. The order and the switching are `OrderedSubset`'s.
public enum TerminalFallbackFonts {
    public static let defaults = ["Symbols Nerd Font Mono", "Symbols Nerd Font"]

    public static func stored(_ fonts: [String]) -> String { fonts.joined(separator: ",") }

    /// The list a stored text means: each name trimmed, an empty one skipped and a repeat dropped.
    public static func fonts(from stored: String) -> [String] {
        OrderedSubset.cleaned(stored.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.isEmpty == false })
    }

    /// What the add menu offers: the package's own two (so a font taken out can come back) and the installed families, none that is already listed or has a comma.
    public static func addable(installed: [String], listed: [String]) -> [String] {
        OrderedSubset.cleaned(defaults + installed).filter { listed.contains($0) == false && $0.contains(",") == false }
    }
}
