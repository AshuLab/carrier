import SwiftUI
import UIKit

/// One column of rows, each as tall as it was measured. A row that is not measured yet has an estimate, and the first measure replaces it: when the row is above what the person sees, the offset moves by the difference in the same pass,
/// so what they look at stays where it is. The layout is the feed's own and not a list's because a list cannot say, row by row, what a size that changes above the screen does to the offset.
final class FeedLayout: UICollectionViewLayout {
    /// The rows in order, set by the controller before the collection learns of them.
    private(set) var ids: [String] = []
    /// What an unmeasured row is taken to be, by id and width.
    var estimate: (String, CGFloat) -> CGFloat = { _, _ in 80 }
    /// Told when a row is measured and what it was before (nil when it had only an estimate), for the numbers.
    var measured: ((String, CGFloat) -> Void)?
    /// For how long a change of height of the touched row is the person's.
    static let touchLasts: CFTimeInterval = 1.5
    /// The row a person put a finger on, and when: a height that row takes within a moment is theirs (they opened or folded something in it), and what they touched stays where it is instead of the offset following the change.
    var touched: (id: String, at: CFTimeInterval)?
    /// Told when the touched row changes height, so the feed lets go of the end it follows.
    var touchedResized: (() -> Void)?
    /// The widest a row is: on a wide screen (iPad, an open iPhone Duo) the column is centred and lines stay readable.
    static let widest: CGFloat = 760
    /// A phone on its side keeps its whole width.
    static func column(of view: UIView) -> CGFloat { view.traitCollection.verticalSizeClass == .compact ? view.bounds.width : min(view.bounds.width, widest) }
    var gap: CGFloat
    let top: CGFloat
    let bottom: CGFloat

    private var heights: [String: CGFloat] = [:]
    private var tops: [CGFloat] = []
    private var rowHeights: [CGFloat] = []
    private var total: CGFloat = 0
    private(set) var width: CGFloat = 0
    private var column: CGFloat { collectionView.map(Self.column) ?? width }
    private var cached: [String: UICollectionViewLayoutAttributes] = [:]
    /// The row the next pass of layout keeps where it is: its top stays `distance` under the top of what the person sees. Rows go in above it, and the offset is moved in the pass itself, before any cell is made for it:
    /// made after, the cells of the rows that came in would be drawn at the old offset and thrown away.
    var keeping: (id: String, distance: CGFloat)?

    /// Every row is asked again for a new width: the controller puts the row the person reads back where it was, for UIKit has moved the offset by then.
    var widthChanged: (() -> Void)?

    init(gap: CGFloat, top: CGFloat, bottom: CGFloat) {
        (self.gap, self.top, self.bottom) = (gap, top, bottom)
        super.init()
    }

    required init?(coder: NSCoder) { nil }

    /// The rows now: what is kept of the heights is the rows' that are still there.
    func set(ids new: [String]) {
        ids = new
        if heights.count > new.count * 2 {
            let live = Set(new)
            heights = heights.filter { live.contains($0.key) }
        }
    }

    /// How many rows were measured, and how many only have an estimate, for the numbers.
    var measuredCount: Int { ids.reduce(0) { $0 + (heights[$1] == nil ? 0 : 1) } }

    func offset(of id: String) -> CGFloat? {
        guard let index = ids.firstIndex(of: id), index < tops.count else { return nil }
        return tops[index]
    }

    /// Its height as laid out, a measure or a guess.
    func rowHeight(of id: String) -> CGFloat? {
        guard let index = ids.firstIndex(of: id), index < rowHeights.count else { return nil }
        return rowHeights[index]
    }

    func height(of id: String) -> CGFloat? { heights[id] }

    override func prepare() {
        super.prepare()
        let now = collectionView?.bounds.width ?? 0
        if now != width {
            width = now
            heights = [:]
            widthChanged?()
        }
        tops = []
        rowHeights = []
        tops.reserveCapacity(ids.count)
        rowHeights.reserveCapacity(ids.count)
        var y = top
        for id in ids {
            let height = heights[id] ?? estimate(id, column)
            tops.append(y)
            rowHeights.append(height)
            y += height + gap
        }
        total = ids.isEmpty ? top + bottom : y - gap + bottom
        cached = [:]
        if let keep = keeping, let view = collectionView, let index = ids.firstIndex(of: keep.id) {
            keeping = nil
            let target = tops[index] - keep.distance - view.adjustedContentInset.top
            if abs(view.contentOffset.y - target) > 0.5 { view.contentOffset.y = target }
        }
    }

    override var collectionViewContentSize: CGSize { CGSize(width: width, height: total) }

    private func attributes(at index: Int) -> UICollectionViewLayoutAttributes {
        let id = ids[index]
        if let made = cached[id] { return made }
        let made = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: index, section: 0))
        made.frame = CGRect(x: ((width - column) / 2).rounded(), y: tops[index], width: column, height: rowHeights[index])
        cached[id] = made
        return made
    }

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        guard tops.count == ids.count, ids.isEmpty == false else { return [] }
        // the first row whose bottom is under the top of the rect
        var low = 0, high = ids.count
        while low < high {
            let middle = (low + high) / 2
            if tops[middle] + rowHeights[middle] < rect.minY { low = middle + 1 } else { high = middle }
        }
        var found: [UICollectionViewLayoutAttributes] = []
        var index = low
        while index < ids.count, tops[index] <= rect.maxY {
            found.append(attributes(at: index))
            index += 1
        }
        return found
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        guard tops.count == ids.count, indexPath.item < ids.count else { return nil }
        return attributes(at: indexPath.item)
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        // a scroll asks nothing
        newBounds.width != width
    }

    override func shouldInvalidateLayout(forPreferredLayoutAttributes preferred: UICollectionViewLayoutAttributes, withOriginalAttributes original: UICollectionViewLayoutAttributes) -> Bool {
        abs(preferred.size.height - original.size.height) > 0.5
    }

    override func invalidationContext(forPreferredLayoutAttributes preferred: UICollectionViewLayoutAttributes, withOriginalAttributes original: UICollectionViewLayoutAttributes) -> UICollectionViewLayoutInvalidationContext {
        let context = super.invalidationContext(forPreferredLayoutAttributes: preferred, withOriginalAttributes: original)
        let index = preferred.indexPath.item
        guard index < ids.count, let view = collectionView else { return context }
        let id = ids[index]
        let height = ceil(preferred.size.height * view.traitCollection.displayScale) / view.traitCollection.displayScale
        let delta = height - original.size.height
        heights[id] = height
        if let touched, touched.id == id, CACurrentMediaTime() - touched.at < Self.touchLasts {
            // opened or folded by the person: the change is under the line they touched, which stays where it is
            touchedResized?()
        } else if tops[index] < view.contentOffset.y + view.adjustedContentInset.top {
            // the row starts above what the person sees: what they see is moved by what the row grew, and does not move
            context.contentOffsetAdjustment.y += delta
        }
        measured?(id, delta)
        return context
    }

    /// Every height is asked again: the text got another size.
    func resetHeights() {
        heights = [:]
        invalidateLayout()
    }

    /// Whether the row's height is a measure and not a guess.
    func isMeasured(_ id: String) -> Bool { heights[id] != nil }

    /// Takes the height a row has now as the guess to replace: a row whose content changed is measured again.
    func forget(_ id: String) { heights[id] = nil }
}

extension View {
    /// The dock and the message box as wide as the feed's column.
    func chatColumn() -> some View { modifier(ChatColumn()) }
}

private struct ChatColumn: ViewModifier {
    @Environment(\.verticalSizeClass) private var height

    func body(content: Content) -> some View { content.frame(maxWidth: height == .compact ? nil : FeedLayout.widest).frame(maxWidth: .infinity) }
}
