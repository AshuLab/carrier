import Foundation

// How a word of the palette's box matches a row's title (docs/macos/palette.md). The words of the box are separated by spaces and every one has to match.

/// Lowercase, no accents: "Inicio" and "inicio" and "ínicio" are the same word.
func paletteFold(_ text: String) -> String { text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }

/// How well `word` matches `title`, nil for no match: 3 at the start of the title, 2 at the start of one of its words, 1 inside one, 0 for its letters in order.
/// The letters in order count only for a word of at least three letters whose first and last matched letters are no further apart than twice its length, so
/// "home" finds Home and not "Switch to the light theme".
func paletteScore(_ word: String, in title: String) -> Int? {
    let word = paletteFold(word), text = paletteFold(title)
    guard word.isEmpty == false else { return nil }
    if let found = text.range(of: word) {
        guard found.lowerBound > text.startIndex else { return 3 }
        let before = text[text.index(before: found.lowerBound)]
        return before.isLetter || before.isNumber ? 1 : 2
    }
    guard word.count >= 3 else { return nil }
    let letters = Array(word), chars = Array(text)
    // every place the first letter is, taking the next letters as soon as they come: the tightest match that starts there
    for start in chars.indices where chars[start] == letters[0] {
        var at = start
        var matched = 1
        while matched < letters.count, at + 1 < chars.count {
            at += 1
            if chars[at] == letters[matched] { matched += 1 }
        }
        if matched == letters.count, at - start <= letters.count * 2 { return 0 }
    }
    return nil
}

/// The sum of what each word of `query` scores, taking for each the best of `texts` (a row's title and what else it is found by); nil when a word
/// matches none of them. An empty `query` matches everything with 0.
func paletteScore(query: String, in texts: [String]) -> Int? {
    var total = 0
    for word in query.split(whereSeparator: \.isWhitespace) {
        guard let score = texts.compactMap({ paletteScore(String(word), in: $0) }).max() else { return nil }
        total += score
    }
    return total
}
