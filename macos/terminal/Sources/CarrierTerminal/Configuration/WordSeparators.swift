import Foundation

/// The rule for the Unicode scalars (code points) that end a word on a double click (`TerminalConfiguration.Behavior.wordSeparators`).
/// The library selects the word; this decides which codepoints it is told end one.
public enum WordSeparators {
    /// The library's own rule, so a double click selects as it always did: quotes, brackets, `| : ; , $ < >`, the backtick and the box bar.
    public static let defaultText = "'\"│`|:;,()[]{}<>$"
    /// The most scalars kept; a longer text is cut.
    public static let maxCount = 64

    /// The text as the setting keeps it: each scalar once, in the place it first appears (a decomposed e and its combining mark are two scalars, so a plain e would end a word), with the blanks and control characters dropped
    /// (a blank always ends a word, so it never needs listing) and at most `maxCount` scalars.
    public static func normalized(_ text: String) -> String {
        var seen = Set<Unicode.Scalar>()
        var kept = String.UnicodeScalarView()
        for scalar in text.unicodeScalars where kept.count < maxCount {
            guard scalar.value > 0x20, scalar.value != 0x7F, scalar.properties.generalCategory != .control, seen.insert(scalar).inserted else { continue }
            kept.append(scalar)
        }
        return String(kept)
    }

    /// What the library is given: the scalars of the text, and space, tab and NUL, which always end a word.
    /// Never empty, so the library never falls back to its own set.
    static func codepoints(_ text: String) -> [UInt32] {
        [0, 0x09, 0x20] + normalized(text).unicodeScalars.map(\.value)
    }
}
