import Foundation
import Observation

// Find in a step's whole text (the phone's "See all"). The file explorer's find (`FileFind`) is for the rows of a file's text and runs where the bar is; a step's text can be tens of thousands of lines, so this one
// runs off the main thread and gives way to the next key. It shares what is the same: the limit of matches (`findLimit`), the step round the ends (`findStep`) and the words of the count.

/// One place the query is in the text: the line (an index of `StepDocument.lines`) and where in it, in UTF-16 units, which is what the view that draws the line counts in.
public struct LineMatch: Equatable, Sendable {
    public let line: Int
    public let start: Int
    public let length: Int
}

/// Every place `query` is in `lines`, in order, at most `limit`: without regard to case or accents (`e` finds `É`), as many on one line as there are, none overlapping. The line that says where the server cut the text is not text and is not searched.
/// Nil when `isCancelled` said so (it is asked every few hundred lines), so a search the next key replaced costs no more than that. An empty query finds nothing.
public func findInLines(_ query: String, in lines: [StepLine], limit: Int = findLimit, isCancelled: () -> Bool = { false }) -> [LineMatch]? {
    guard query.isEmpty == false else { return [] }
    var found: [LineMatch] = []
    let options: NSString.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
    for (index, line) in lines.enumerated() where line.kind != .gap {
        if index % 256 == 0, isCancelled() { return nil }
        let text = line.text as NSString
        var from = 0
        while from < text.length {
            let hit = text.range(of: query, options: options, range: NSRange(location: from, length: text.length - from))
            guard hit.location != NSNotFound, hit.length > 0 else { break }
            found.append(LineMatch(line: index, start: hit.location, length: hit.length))
            if found.count == limit { return found }
            from = hit.location + hit.length
        }
    }
    return found
}

/// The index in `matches` of the first one at or after `line`, going round to the first when there is none (the match to show first when the person looks at that line); 0 for no matches.
public func firstMatch(atOrAfter line: Int, in matches: [LineMatch]) -> Int {
    var (low, high) = (0, matches.count)
    while low < high {
        let middle = (low + high) / 2
        if matches[middle].line < line { low = middle + 1 } else { high = middle }
    }
    return low < matches.count ? low : 0
}

/// The matches of the query typed in a step's view, and the one the person is on. A key cancels the search of the one before it; the matches come when it ends, and the count says nothing until then.
@MainActor @Observable public final class StepFinder {
    public var query = "" {
        didSet {
            guard query != oldValue else { return }
            current = 0
            search(goes: true)
        }
    }
    public private(set) var matches: [LineMatch] = []
    /// The index in `matches` of the match the person is on.
    public private(set) var current = 0
    /// A search is running.
    public private(set) var searching = false
    /// Moves each time the person asks for another match, so the view goes to it even when the index is the same (one match, going round).
    public private(set) var moves = 0
    @ObservationIgnored private var lines: [StepLine] = []
    @ObservationIgnored private var task: Task<Void, Never>?

    public init() {}

    public var currentMatch: LineMatch? { matches.indices.contains(current) ? matches[current] : nil }
    /// The matches stopped at `findLimit`: there may be more.
    public var capped: Bool { matches.count >= findLimit }

    /// "3 of 12" (with a plus when the list was cut), "No results" when it ended with none, and nothing before anything was typed or while it looks.
    public func countText(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        if query.isEmpty || searching { return "" }
        if matches.isEmpty { return Copy.explorerFindNone(bundle: bundle, locale: locale) }
        let (now, total) = (current + 1, matches.count)
        return capped ? Copy.explorerFindCountMore(current: now, total: total, bundle: bundle, locale: locale) : Copy.explorerFindCount(current: now, total: total, bundle: bundle, locale: locale)
    }

    /// The text there is to look in: the first one, or a longer one of a step that goes on. The query is looked for again and the person stays on the match they were on, as far as the new text goes.
    public func use(_ lines: [StepLine]) {
        guard lines != self.lines else { return }
        self.lines = lines
        search(goes: false)
    }

    public func step(_ by: Int) {
        guard matches.isEmpty == false else { return }
        current = findStep(current, by: by, count: matches.count)
        moves += 1
    }

    /// Goes to the first match at or after `line`, as the person's own place.
    public func start(at line: Int) {
        current = firstMatch(atOrAfter: line, in: matches)
        moves += 1
    }

    public func close() {
        task?.cancel()
        (query, matches, current, searching) = ("", [], 0, false)
    }

    /// `goes`: the view goes to the first match when the search ends (a new query), and stays where it is when it only looks again (the text grew).
    private func search(goes: Bool) {
        task?.cancel()
        let query = query, lines = lines
        guard query.isEmpty == false else {
            (matches, current, searching) = ([], 0, false)
            return
        }
        searching = true
        task = Task.detached(priority: .userInitiated) { [weak self] in
            let found = findInLines(query, in: lines, isCancelled: { Task.isCancelled })
            guard let found, Task.isCancelled == false else { return }
            await self?.finish(found, for: query, goes: goes)
        }
    }

    private func finish(_ found: [LineMatch], for asked: String, goes: Bool) {
        guard asked == query else { return }
        matches = found
        current = min(current, max(found.count - 1, 0))
        searching = false
        if goes { moves += 1 }
    }
}
