import Foundation
import Observation

// Find in the open file (docs/specs/file-explorer.md, "Around the preview"): where a word is in the rows of the text, and the bar's state. The matches are pure; the view
// only draws them and scrolls to the current one.

/// The most matches kept: a megabyte of text and a one-letter query would otherwise make hundreds of thousands.
public let findLimit = 10_000

/// One place the query was found: the id of the row (`CodeLine.id`) and where in its characters.
public struct FindMatch: Equatable, Sendable {
    public let row: Int
    public let start: Int
    public let length: Int
}

extension CodeLine {
    /// What the row says, with its colours taken off.
    public var text: String { tokens.map(\.text).joined() }
}

/// Every place `query` is in `lines`, in order, as typed and without regard to case, at most `limit`. A match is inside one row: a line that wraps into rows by its length
/// (`codeLines`, 2,000 characters) is not found across the break. An empty query finds nothing.
public func findMatches(_ query: String, in lines: [CodeLine], limit: Int = findLimit) -> [FindMatch] {
    guard query.isEmpty == false else { return [] }
    var found: [FindMatch] = []
    for line in lines {
        let text = line.text
        var from = text.startIndex
        while let hit = text.range(of: query, options: .caseInsensitive, range: from..<text.endIndex), hit.isEmpty == false {
            found.append(FindMatch(row: line.id, start: text.distance(from: text.startIndex, to: hit.lowerBound), length: text.distance(from: hit.lowerBound, to: hit.upperBound)))
            if found.count == limit { return found }
            from = hit.upperBound
        }
    }
    return found
}

/// The match `step` places from `current` (1 is next, -1 previous), going round at the ends.
public func findStep(_ current: Int, by step: Int, count: Int) -> Int {
    guard count > 0 else { return 0 }
    return ((current + step) % count + count) % count
}

/// The find bar of the open file: whether it is open, what was typed and the match the person is on.
@MainActor @Observable public final class FileFind {
    public private(set) var isOpen = false
    public var query = "" {
        didSet {
            guard query != oldValue else { return }
            current = 0
            search()
        }
    }
    public private(set) var matches: [FindMatch] = []
    /// The index in `matches` of the match the person is on.
    public private(set) var current = 0
    /// Moves each time the bar is asked for, so the field takes the keyboard again when it is already open.
    public private(set) var asked = 0
    @ObservationIgnored private var lines: [CodeLine] = []

    public init() {}

    /// The matches stopped at `findLimit`: there may be more.
    public var capped: Bool { matches.count >= findLimit }
    /// What the bar says of the matches: "2 of 5" (with a plus when the list was cut), "No results", and nothing before anything was typed.
    public func countText(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        if query.isEmpty { return "" }
        if matches.isEmpty { return Copy.explorerFindNone(bundle: bundle, locale: locale) }
        let (now, total) = (current + 1, matches.count)
        return capped ? Copy.explorerFindCountMore(current: now, total: total, bundle: bundle, locale: locale) : Copy.explorerFindCount(current: now, total: total, bundle: bundle, locale: locale)
    }

    public var currentMatch: FindMatch? { matches.indices.contains(current) ? matches[current] : nil }

    public func open() {
        isOpen = true
        asked += 1
    }

    public func close() {
        (isOpen, query, matches, current) = (false, "", [], 0)
    }

    public func step(_ by: Int) { current = findStep(current, by: by, count: matches.count) }

    /// The text was read again: the same query is looked for in it, keeping the match it was on as far as the new text goes.
    func refresh(_ lines: [CodeLine]) {
        self.lines = lines
        search()
    }

    private func search() {
        matches = findMatches(query, in: lines)
        current = min(current, max(matches.count - 1, 0))
    }
}
