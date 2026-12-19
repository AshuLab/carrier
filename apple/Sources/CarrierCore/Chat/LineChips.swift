import Foundation

// What a file explorer puts in the message box: the lines of a file, or a file, as a chip (docs/specs/file-explorer.md, "The app"). The chip is text in the message,
// `src/a.ts:36-38`, which the box draws as a pill; the host is told no more than the words and has no kind of reference for it.

/// Whether the text has `chip` as a word of its own: whitespace or the edge of the text on both sides. `a.ts:3` is not in `a.ts:3-5`, and `src/a.ts` is not in `src/a.ts:3-5`
/// (`tokenSpans` ends a word more loosely, for drawing a pill, and would say it is).
public func holdsChip(_ chip: String, in text: String) -> Bool {
    guard chip.isEmpty == false else { return false }
    let ns = text as NSString
    var from = 0
    while from < ns.length {
        let found = ns.range(of: chip, options: .literal, range: NSRange(location: from, length: ns.length - from))
        guard found.location != NSNotFound else { return false }
        from = found.location + 1
        let after = NSMaxRange(found)
        let starts = found.location == 0 || gap(ns.character(at: found.location - 1))
        let ends = after == ns.length || gap(ns.character(at: after))
        if starts, ends { return true }
    }
    return false
}

private func gap(_ unit: unichar) -> Bool {
    UnicodeScalar(unit).map { CharacterSet.whitespacesAndNewlines.contains($0) } ?? false
}

/// The text with `chip` at its end, as a word of its own followed by a space so the person goes on writing. A text that already has the chip as a word is left as it is.
public func appendingChip(_ chip: String, to text: String) -> String {
    guard holdsChip(chip, in: text) == false else { return text }
    let gap = text.isEmpty || text.last?.isWhitespace == true ? "" : " "
    return text + gap + chip + " "
}

extension ConversationModel {
    /// Puts the chip in the box, after what is typed, and remembers it is a chip so the box draws a pill (`lineChips`).
    public func attach(chip: String) {
        // not cleared on send: the box draws only the chips its text still holds, and the next attach drops the rest
        lineChips = lineChips.filter { holdsChip($0, in: draft) }
        if lineChips.contains(chip) == false { lineChips.append(chip) }
        draft = appendingChip(chip, to: draft)
    }
}
