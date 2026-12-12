import Foundation

// What a file explorer puts in the message box: the lines of a file, or a file, as a chip (docs/specs/file-explorer.md, "The app"). The chip is text in the message,
// `src/a.ts:36-38`, which the box draws as a pill; the host is told no more than the words and has no kind of reference for it.

/// The text with `chip` at its end, as a word of its own followed by a space so the person goes on writing. A text that already names the chip is left as it is.
public func appendingChip(_ chip: String, to text: String) -> String {
    guard tokenSpans(in: text, tokens: [chip]).isEmpty else { return text }
    let gap = text.isEmpty || text.last?.isWhitespace == true ? "" : " "
    return text + gap + chip + " "
}

extension ConversationModel {
    /// Puts the chip in the box, after what is typed, and remembers it is a chip so the box draws a pill (`lineChips`).
    public func attach(chip: String) {
        lineChips = lineChips.filter { tokenSpans(in: draft, tokens: [$0]).isEmpty == false }
        if lineChips.contains(chip) == false { lineChips.append(chip) }
        draft = appendingChip(chip, to: draft)
    }
}
