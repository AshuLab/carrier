import Foundation

/// The rule for the Unicode scalars (code points) that end a word on a double click (Settings › Terminal › Input and panes › Keyboard and mouse), as the preference keeps them.
/// The default, the limit and the rule are the terminal package's `WordSeparators` (`theWordSeparatorsRuleIsThePackages` in `TerminalLookMappingTests` compares them), which `CarrierCore` cannot import.
public enum TerminalWordSeparators {
    /// The terminal library's own rule: quotes, brackets, `| : ; , $ < >`, the backtick and the box bar.
    public static let defaultText = "'\"│`|:;,()[]{}<>$"
    public static let maxCount = 64

    /// The text as it is kept: each scalar once, in the place it first appears (a decomposed e and its combining mark are two scalars, so a plain e would end a word); blanks and control characters dropped (space and tab always end a word, so they are never listed);
    /// at most `maxCount` scalars. Empty means only blanks end a word.
    public static func normalized(_ text: String) -> String {
        var seen = Set<Unicode.Scalar>()
        var kept = String.UnicodeScalarView()
        for scalar in text.unicodeScalars where kept.count < maxCount {
            guard scalar.value > 0x20, scalar.value != 0x7F, scalar.properties.generalCategory != .control, seen.insert(scalar).inserted else { continue }
            kept.append(scalar)
        }
        return String(kept)
    }
}
