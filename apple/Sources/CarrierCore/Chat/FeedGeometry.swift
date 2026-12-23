import CoreGraphics

/// Where a person left a feed: how far under the top of what they see a row starts.
public struct FeedPlace: Equatable, Sendable {
    public let row: String
    public let distance: CGFloat

    public init(row: String, distance: CGFloat) { (self.row, self.distance) = (row, distance) }
}

/// Where each row of a feed stands: one column, each row as tall as it was measured or, until then, as the mean of the ones that were.
public struct FeedGeometry {
    public private(set) var ids: [String] = []
    public private(set) var total: CGFloat = 0
    public var gap: CGFloat = 0 { didSet { if gap != oldValue { place() } } }
    public var padding: CGFloat = 0 { didSet { if padding != oldValue { place() } } }
    private var heights: [String: CGFloat] = [:]
    private var stale: Set<String> = []
    private var tops: [CGFloat] = []
    private var indexes: [String: Int] = [:]
    private var estimate: CGFloat = 80

    public init() {}

    public mutating func set(ids new: [String]) {
        guard new != ids else { return }
        ids = new
        indexes = Dictionary(new.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        heights = heights.filter { indexes[$0.key] != nil }
        stale = stale.filter { indexes[$0] != nil }
        place()
    }

    /// Takes the measures of some rows; false when they say what was held already.
    @discardableResult
    public mutating func measure(_ measured: [String: CGFloat]) -> Bool {
        stale.subtract(measured.keys)
        let changed = measured.filter { indexes[$0.key] != nil && abs((heights[$0.key] ?? -1) - $0.value) > 0.5 }
        guard changed.isEmpty == false else { return false }
        heights.merge(changed) { $1 }
        place()
        return true
    }

    /// The heights are guesses again (another width, a row that says something else): they stand until the row is measured.
    public mutating func forgetHeights() { stale = Set(heights.keys) }
    public mutating func forgetHeight(of id: String) { if heights[id] != nil { stale.insert(id) } }

    public func isMeasured(_ id: String) -> Bool { heights[id] != nil && stale.contains(id) == false }
    public func index(of id: String) -> Int? { indexes[id] }
    public func top(of id: String) -> CGFloat? { indexes[id].map { tops[$0] } }
    public func height(of id: String) -> CGFloat { heights[id] ?? estimate }

    /// The rows any part of which is between `low` and `high`.
    public func rows(from low: CGFloat, to high: CGFloat) -> Range<Int> {
        let first = firstRow(endingAfter: low)
        var end = first
        while end < ids.count, tops[end] < high { end += 1 }
        return first..<end
    }

    /// The row to keep under the person's eye while the ones around it change, when what they see goes from `y` to `end`: the first on screen whose height is known, so one that comes in at the top grows upwards.
    public func place(at y: CGFloat, to end: CGFloat, keeping: (String) -> Bool = { _ in true }) -> FeedPlace? {
        let seen = rows(from: y, to: end).filter { keeping(ids[$0]) }
        guard let index = seen.first(where: { isMeasured(ids[$0]) }) ?? seen.first else { return nil }
        return FeedPlace(row: ids[index], distance: tops[index] - y)
    }

    /// Where what is seen has to start for the row to be where `place` says; nil for a row that is not there.
    public func offset(for place: FeedPlace) -> CGFloat? { top(of: place.row).map { $0 - place.distance } }

    private func firstRow(endingAfter y: CGFloat) -> Int {
        var low = 0, high = ids.count
        while low < high {
            let middle = (low + high) / 2
            if tops[middle] + height(of: ids[middle]) <= y { low = middle + 1 } else { high = middle }
        }
        return low
    }

    private mutating func place() {
        if heights.isEmpty == false { estimate = (heights.values.reduce(0, +) / CGFloat(heights.count)).rounded() }
        tops = []
        tops.reserveCapacity(ids.count)
        var y = padding
        for id in ids {
            tops.append(y)
            y += height(of: id) + gap
        }
        total = ids.isEmpty ? padding * 2 : y - gap + padding
    }
}

/// Whether a feed keeps its end in view: until the person moves away from it, and again when they come back.
public struct FeedFollow: Equatable, Sendable {
    public private(set) var following = true
    /// How near the end counts as being at it.
    public static let reach: CGFloat = 24

    public init(following: Bool = true) { self.following = following }

    /// The person moved the feed from `old` to `new`, with `room` at its end for what floats there, which is not needed to be at the end; the feed's own moves are never told here, and content that grows moves nobody.
    public mutating func moved(from old: CGFloat, to new: CGFloat, end: CGFloat, room: CGFloat = 0) {
        if new < old, new < end - 0.05 { following = false }
        if new > old, new >= end - room - Self.reach { following = true }
    }

    public mutating func goToEnd() { following = true }
    public mutating func letGo() { following = false }
}

/// A feed that follows its end and stands `lift` past where its last row rests: until something at the end changes, from the first row that was seen.
public struct FeedStill: Equatable, Sendable {
    private let row: String
    private let below: CGFloat
    public let lift: CGFloat

    public init?(row: String, lift: CGFloat, in geometry: FeedGeometry) {
        guard let top = geometry.top(of: row) else { return nil }
        (self.row, self.below, self.lift) = (row, geometry.total - top, lift)
    }

    public func holds(in geometry: FeedGeometry) -> Bool { geometry.top(of: row).map { abs(geometry.total - $0 - below) < 0.5 } ?? false }
}

/// How far above what is seen older rows are read ahead: more than a pane, and more the faster the person goes up, so the top is not reached before they come.
public func olderReach(pane: CGFloat, speed: CGFloat) -> CGFloat {
    max(700, pane * 1.25) + min(max(0, speed) * 0.6, pane * 1.75)
}
