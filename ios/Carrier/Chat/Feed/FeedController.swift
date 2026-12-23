import CarrierCore
import CarrierUI
import os
import SwiftUI
import UIKit

/// What the person chose in Settings that the rows' heights depend on.
struct FeedMeasure: Equatable {
    var lineSpacing = ChatLineSpacing.normal
    var messageSpacing = MessageSpacing.comfortable
    var mono = MonospaceSettings()
}

/// The feed's list: one column of rows in a collection view with `FeedLayout`, each row a SwiftUI view in its cell. It is UIKit because the rest is the person's: the row they are reading stays where it is when older ones go in on top or a row
/// above them is measured, the end is in view when it opens and follows what is written while they are at it, and none of that takes a pass of layout the person can see.
@MainActor final class FeedController: UIViewController, UICollectionViewDataSource, UICollectionViewDataSourcePrefetching, UICollectionViewDelegate {
    /// What the feed tells the screen about where the person is.
    struct Report {
        /// The last row, when the person is at the end of the feed.
        var atEnd: ((Bool) -> Void)?
        /// The person is near the top and older rows are to be read.
        var nearTop: (() -> Void)?
        /// Whether older rows are still to be read.
        var hasOlder: () -> Bool = { false }
    }

    private let layout = FeedLayout(gap: Tokens.Space.s12, top: Tokens.Space.s12, bottom: Tokens.Space.s12)
    private let collection: FeedCollectionView
    /// What covers the feed on each side (the bar, the foot, the keyboard): the rows scroll under it and rest clear of it.
    /// Another screen pushed over the chat shows its own keyboard and bars, which are not the chat's: the insets are kept while the feed is not on screen and applied when it comes back.
    var insets = UIEdgeInsets.zero {
        didSet { if onScreen { apply(insets) } }
    }
    var room: CGFloat? {
        willSet { if following, room != nil, newValue != room { heldEnd = CACurrentMediaTime() < cardCameWithOutput ? nil : restingEnd } }
        didSet { if room != oldValue, onScreen { apply(insets) } }
    }
    private var heldEnd: CGFloat?
    private var approval: String?
    /// Until when the dock's room is followed: a card came in the same read as new output, which has to end above it. The card is measured more than once, so it is a while and not one change.
    private var cardCameWithOutput: CFTimeInterval = 0
    private var onScreen = true
    private var applied = UIEdgeInsets.zero

    private func apply(_ given: UIEdgeInsets) {
        var now = given
        now.bottom += room ?? 0
        guard now != applied else { return }
        let before = applied
        applied = now
        collection.contentInset = now
        collection.verticalScrollIndicatorInsets = now
        // a bar that grows or shrinks moves what the person reads by as much as it took: the offset follows it, as the adjusted inset did
        if placed { collection.contentOffset.y -= now.top - before.top }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        onScreen = false
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        onScreen = true
        apply(insets)
    }
    private var order: [String] = []
    private var items: [String: FeedItem] = [:]
    private var latest: [FeedItem] = []
    /// Whether the end follows what comes: set while the person is at the end, let go when they scroll away from it.
    private(set) var following = true
    private var placed = false
    private var lastReportedAtEnd: Bool?
    /// What the rows' heights were measured with: a text size or a size of the phone's that changes makes them all guesses again.
    private struct Sizing: Equatable {
        var category: UIContentSizeCategory
        var scale: TypeScale
        var measure = FeedMeasure()
    }
    var measure = FeedMeasure() {
        didSet {
            layout.gap = measure.messageSpacing.gap
            sizingChanged()
        }
    }
    private var sizing = Sizing(category: .large, scale: TypeScale())
    /// An animated scroll is running (the pill's, the status bar's, VoiceOver's): the layout does not cut it to a jump. `assisted` is one the person's own gesture asked for, which decides `following` as a drag does.
    private var animatingUntil: CFTimeInterval = 0
    private var assisted = false
    private var isAnimating: Bool { CACurrentMediaTime() < animatingUntil }
    /// What `estimate` made of each row, kept while the row, its width and its content are the same.
    private var estimates: [String: (width: CGFloat, item: FeedItem, height: CGFloat)] = [:]
    var report = Report()
    /// The view of a row, given the row.
    var content: (FeedItem) -> AnyView = { _ in AnyView(EmptyView()) }
    let meter = FeedMeter()
    private let signposts = OSSignposter(subsystem: "dev.ashulab.carrier.ios", category: "feed")

    init() {
        collection = FeedCollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
        layout.estimate = { [unowned self] id, width in estimate(id, width: width) }
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (controller: FeedController, _) in controller.sizingChanged() }
    }

    private var currentSizing: Sizing { Sizing(category: traitCollection.preferredContentSizeCategory, scale: TextSize.shared.scale, measure: measure) }

    /// The phone's text got another size: every height is a guess again, and the row the person reads stays under their eye (the end stays the end: `following` sticks to it after the layout).
    private func sizingChanged() {
        let now = currentSizing
        guard now != sizing else { return }
        sizing = now
        estimates = [:]
        guard placed else { return }
        layout.keeping = following ? nil : anchorRow()
        layout.resetHeights()
    }

    required init?(coder: NSCoder) { nil }

    override func loadView() {
        collection.dataSource = self
        collection.delegate = self
        collection.prefetchDataSource = self
        collection.backgroundColor = .clear
        collection.accessibilityIdentifier = "feed"
        // the screen gives the feed the room the bar, the foot and the keyboard take (`insets`): the feed itself runs under them
        collection.contentInsetAdjustmentBehavior = .never
        // the rows pass under the bar and the foot: the system's soft edge keeps what is under them from fighting with the title and the box
        collection.topEdgeEffect.style = .soft
        collection.bottomEdgeEffect.style = .hard
        collection.keyboardDismissMode = .interactive
        collection.alwaysBounceVertical = true
        collection.showsHorizontalScrollIndicator = false
        collection.isPrefetchingEnabled = true
        collection.selfSizingInvalidation = .enabledIncludingConstraints
        collection.afterLayout = { [unowned self] in stickIfFollowing() }
        collection.assistiveScroll = { [unowned self] in animationBegins(byPerson: true) }
        let watcher = FeedTouchWatcher()
        watcher.began = { [unowned self] point in touched(at: point) }
        collection.addGestureRecognizer(watcher)
        layout.touchedResized = { [unowned self] in following = false }
        view = collection
    }

    private let registration = UICollectionView.CellRegistration<FeedCell, FeedCellContent> { cell, _, row in
        cell.backgroundConfiguration = .clear()
        cell.contentConfiguration = UIHostingConfiguration { row.view }.margins(.all, 0)
        cell.known = row.known.map { (height: $0, until: CACurrentMediaTime() + 0.2) }
        cell.grows = row.grows
        cell.measured = nil
    }

    /// What a cell is made of: the view of its row, and its height when the layout has measured it.
    struct FeedCellContent {
        let view: AnyView
        let known: CGFloat?
        /// The row grows by itself (the message being written): what was measured is not taken to hold.
        let grows: Bool
    }

    // MARK: rows

    func update(items new: [FeedItem], approval id: String?) {
        if let id, id != approval, let last = new.last(where: { $0.comesAndGoes == false }) {
            let before = latest.last { $0.comesAndGoes == false }
            if before?.id != last.id || before?.content != last.content { cardCameWithOutput = CACurrentMediaTime() + 0.5 }
        }
        approval = id
        latest = new
        applyLatest()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // the rows given before the view had a width are drawn now
        if placed == false { applyLatest() }
    }

    private func applyLatest() {
        guard view.bounds.width > 0 else { return }
        let new = latest
        let ids = new.map(\.id)
        if placed == false {
            guard new.isEmpty == false else { return }
            // set first: laying the collection out asks the controller to lay out again
            placed = true
            sizing = currentSizing
            let began = signposts.beginInterval("feed place", id: signposts.makeSignpostID())
            order = ids
            items = Dictionary(new.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
            layout.set(ids: ids)
            UIView.performWithoutAnimation {
                collection.reloadData()
                following = true
                // the rows at the end are measured as they are drawn and the end moves while they are: it is gone to again until it holds
                for _ in 0..<3 {
                    collection.layoutIfNeeded()
                    stickIfFollowing()
                }
            }
            signposts.endInterval("feed place", began, "\(ids.count) rows")
            meter.placed(rows: ids.count)
            reportEnd()
            return
        }
        guard ids != order || new.contains(where: { items[$0.id] != $0 }) else { return }
        if estimates.count > ids.count * 2 {
            let live = Set(ids)
            estimates = estimates.filter { live.contains($0.key) }
        }
        let began = signposts.beginInterval("feed apply", id: signposts.makeSignpostID())
        let started = CACurrentMediaTime()
        defer { signposts.endInterval("feed apply", began, "\(ids.count) rows") }
        // what the person looks at: the first row on screen, and how far under the top of the screen it starts
        let anchor = anchorRow()
        // the person sent a message: they are at the end of it, wherever they were reading
        if let last = new.last(where: { $0.comesAndGoes == false }), items[last.id] == nil, case .row(.user) = last.content { following = true }
        let changed = new.filter { items[$0.id] != nil && items[$0.id] != $0 }.compactMap { row in order.firstIndex(of: row.id).map { (row.id, $0) } }
        let difference = ids.difference(from: order)
        let removals = difference.compactMap { change -> IndexPath? in if case .remove(let offset, _, _) = change { IndexPath(item: offset, section: 0) } else { nil } }
        let insertions = difference.compactMap { change -> IndexPath? in if case .insert(let offset, _, _) = change { IndexPath(item: offset, section: 0) } else { nil } }
        UIView.performWithoutAnimation {
            collection.performBatchUpdates {
                order = ids
                items = Dictionary(new.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
                layout.set(ids: ids)
                // a row that says something else is measured again
                for (id, _) in changed { layout.forget(id) }
                if following == false { layout.keeping = anchor }
                collection.deleteItems(at: removals)
                collection.insertItems(at: insertions)
            }
            // a row that stays but says something else is drawn again where it is (an index of the new feed)
            let moved = changed.compactMap { id, _ in ids.firstIndex(of: id).map { IndexPath(item: $0, section: 0) } }.filter { insertions.contains($0) == false }
            if moved.isEmpty == false { collection.reconfigureItems(at: moved) }
            collection.layoutIfNeeded()
            layout.keeping = nil
            if following { stickIfFollowing() }
            collection.layoutIfNeeded()
            if following == false, let anchor { meter.kept(anchor, added: insertions.count, in: self, took: CACurrentMediaTime() - started) }
        }
        reportEnd()
        if collection.contentOffset.y < collection.bounds.height { report.nearTop?() }
    }

    /// A finger came down at `point`: the row there is the one whose change of height, a moment after, is the person's own (`FeedLayout.touched`).
    func touched(at point: CGPoint) {
        guard let path = collection.indexPathForItem(at: point), path.item < order.count else { return }
        touched(row: order[path.item])
    }

    func touched(row id: String) {
        layout.touched = (id, CACurrentMediaTime())
        // what opens grows at each frame: none of them is answered with the height of the one before
        guard let index = order.firstIndex(of: id), let cell = collection.cellForItem(at: IndexPath(item: index, section: 0)) as? FeedCell else { return }
        cell.grows = true
        cell.known = nil
    }

    /// Where a row's top is from the top of what the person sees, for the meter.
    func distance(of id: String) -> CGFloat? {
        layout.offset(of: id).map { $0 - (collection.contentOffset.y + collection.adjustedContentInset.top) }
    }

    /// The first row that is on screen, with where its top is from the top of what the person sees.
    private func anchorRow() -> (id: String, distance: CGFloat)? {
        let visibleTop = collection.contentOffset.y + collection.adjustedContentInset.top
        guard let first = collection.indexPathsForVisibleItems.min(), first.item < order.count, let top = layout.offset(of: order[first.item]) else { return nil }
        return (order[first.item], top - visibleTop)
    }

    /// The phone turns: the layout keeps the row the person reads while the width changes, and once the turn is done (the bars have their new height) the row is put back where it was under their eye.
    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        guard placed, following == false, let anchor = anchorRow() else { return }
        coordinator.animate(alongsideTransition: nil) { [weak self] _ in
            guard let self else { return }
            layout.keeping = anchor
            layout.invalidateLayout()
            collection.layoutIfNeeded()
        }
    }

    // MARK: following the end

    var endOffset: CGFloat { max(-collection.adjustedContentInset.top, collection.contentSize.height + collection.adjustedContentInset.bottom - collection.bounds.height) }

    private var restingEnd: CGFloat { collection.contentSize.height + collection.adjustedContentInset.bottom - (room ?? 0) - collection.bounds.height }

    var isAtEnd: Bool { collection.contentOffset.y >= endOffset - (room ?? 0) - Tokens.Space.s24 }

    /// Goes to the end when it follows and is not there: after a layout (a row grew, the keyboard came, the box grew) and after the rows changed. Never while the person's scroll is still moving: past the end that is the system's bounce,
    /// which setting the offset would cut; what grew meanwhile is followed when the scroll comes to rest.
    private func stickIfFollowing() {
        if let heldEnd {
            if abs(restingEnd - heldEnd) < 0.5 { return }
            self.heldEnd = nil
        }
        guard following, isAnimating == false, placed || order.isEmpty == false, abs(collection.contentOffset.y - endOffset) > 0.5, collection.isTracking == false, collection.isDecelerating == false else { return }
        collection.contentOffset.y = endOffset
    }

    /// The pill: the end, eased.
    func scrollToEnd(animated: Bool) {
        following = true
        let eased = animated && UIAccessibility.isReduceMotionEnabled == false
        if eased { animationBegins(byPerson: false) }
        collection.setContentOffset(CGPoint(x: 0, y: endOffset), animated: eased)
        if eased == false { stickIfFollowing() }
        reportEnd()
    }

    private func animationBegins(byPerson: Bool) {
        animatingUntil = CACurrentMediaTime() + 1.5
        assisted = byPerson
    }

    private func animationEnds() {
        animatingUntil = 0
        assisted = false
        if following { stickIfFollowing() }
    }

    private func reportEnd() {
        let atEnd = isAtEnd
        guard atEnd != lastReportedAtEnd else { return }
        lastReportedAtEnd = atEnd
        // told after the pass that asked: the screen's state is not written while it draws
        Task { @MainActor in report.atEnd?(atEnd) }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard placed else { return }
        if scrollView.isDragging || scrollView.isDecelerating || (isAnimating && assisted) { following = isAtEnd }
        reportEnd()
        meter.scrolled()
        if collection.contentOffset.y < collection.bounds.height { report.nearTop?() }
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { animationEnds() }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { stickIfFollowing() }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if decelerate == false { Task { @MainActor in stickIfFollowing() } }
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { animationEnds() }

    /// A tap on the status bar: it is the person's, so the feed lets go of the end as a drag would; the older rows are read on the way, as any scroll near the top asks.
    func scrollViewShouldScrollToTop(_ scrollView: UIScrollView) -> Bool {
        animationBegins(byPerson: true)
        return true
    }

    func scrollViewDidScrollToTop(_ scrollView: UIScrollView) { animationEnds() }

    // MARK: cells

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { order.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let began = signposts.beginInterval("feed cell", id: signposts.makeSignpostID())
        defer { signposts.endInterval("feed cell", began) }
        let item = items[order[indexPath.item]] ?? FeedItem(id: order[indexPath.item], content: .working)
        meter.cell()
        // the message being written, the work that goes on and a row the person just opened something in change height by themselves: they are always measured
        var grows = item.work != nil || layout.touched.map { $0.id == item.id && CACurrentMediaTime() - $0.at < FeedLayout.touchLasts } == true
        switch item.content {
        case .row(.agent(_, _, true)), .preparation: grows = true
        default: break
        }
        return collectionView.dequeueConfiguredReusableCell(using: registration, for: indexPath, item: FeedCellContent(view: content(item), known: grows ? nil : layout.height(of: item.id), grows: grows))
    }

    /// The answers about to come in are read and measured before they are drawn.
    func collectionView(_ collectionView: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
        let texts = indexPaths.compactMap { path -> String? in
            guard path.item < order.count, case .row(.agent(_, let text, false))? = items[order[path.item]]?.content else { return nil }
            return text
        }
        if texts.isEmpty == false { PhoneMarkdownView.prefetch(texts, width: collectionView.bounds.width - 2 * Tokens.Space.s16, dark: collectionView.traitCollection.userInterfaceStyle == .dark) }
    }

    /// Fixture mode's `--fixture-feed-up <points>`: the feed is left that far above its end, as a person reading above it is.
    func scrollUp(by points: CGFloat) {
        following = false
        collection.contentOffset.y = max(-collection.adjustedContentInset.top, endOffset - points)
        reportEnd()
    }

    /// Fixture mode's `--fixture-feed-scroll <points a second>`: the feed is taken from its end to its start (reading older rows when it gets there) and back, as a thumb would, with the frames of each way recorded (`FeedMeter`).
    func playScroll(speed: CGFloat, done: @escaping () -> Void) {
        following = false
        let top = { -self.collection.adjustedContentInset.top }
        meter.record("up speed=\(Int(speed))", step: { [unowned self] dt in
            let y = collection.contentOffset.y - speed * dt
            if y <= top() {
                // at the start of what is read: it waits for the older rows, and goes on when they are in
                collection.contentOffset.y = top()
                return report.hasOlder()
            }
            collection.contentOffset.y = y
            return true
        }, finished: { [unowned self] in
            meter.record("down speed=\(Int(speed))", step: { [unowned self] dt in
                let y = collection.contentOffset.y + speed * dt
                if y >= endOffset {
                    collection.contentOffset.y = endOffset
                    return false
                }
                collection.contentOffset.y = y
                return true
            }, finished: { [unowned self] in
                following = true
                done()
            })
        })
    }

    /// A guess at how tall a row is before it is drawn: its lines at the width, by how many characters a line holds. Close enough that measuring it moves little.
    private func estimate(_ id: String, width: CGFloat) -> CGFloat {
        guard let item = items[id] else { return 60 }
        if let known = estimates[id], known.width == width, known.item == item { return known.height }
        let height = guess(item, width: width)
        estimates[id] = (width, item, height)
        return height
    }

    private func guess(_ item: FeedItem, width: CGFloat) -> CGFloat {
        let perLine = max(20, (width - Tokens.Space.s32) / 8)
        func lines(_ text: String) -> CGFloat { CGFloat(text.split(separator: "\n", omittingEmptySubsequences: false).reduce(0) { $0 + max(1, Int(ceil(Double($1.count) / Double(perLine)))) }) }
        switch item.content {
        case .row(.user(_, let text)): return 28 + lines(text) * 22
        case .row(.agent(_, let text, _)): return 56 + lines(text) * 24
        case .row(.tools), .row(.handedOver), .row(.handedBack): return 56
        case .row(.line), .row(.turnEnd), .row(.decided): return 30
        case .row: return 70
        case .preparation: return 120
        case .working: return 32
        }
    }
}

/// A cell as wide as the layout says and as tall as its row needs: the default asks the content for the width it would like, which for text is one long line.
final class FeedCell: UICollectionViewCell {
    /// The height the layout measured for the row, for the first time the collection asks the cell how tall it is after it was made: the answer is what the layout already has, so the row's view is not laid out to find it again.
    /// Whatever asks later (the row's content changed size) is measured; so is a question that comes after `until`, which is not the first.
    var known: (height: CGFloat, until: CFTimeInterval)?
    /// What the cell measured, for the question that follows at once when the layout takes it (the collection asks again to confirm): it is answered with the same.
    var measured: (height: CGFloat, at: CFTimeInterval)?
    var grows = false
    /// A row is as tall as its content wherever it sits: UIKit gives a cell under the bar or the home indicator that safe area, and the hosted view would add it to the height it asks for.
    override var safeAreaInsets: UIEdgeInsets { .zero }
    /// How many times the cell was asked how tall it is, and how many of those it answered with what the layout had, for the numbers.
    nonisolated(unsafe) static var fitted = 0
    nonisolated(unsafe) static var skipped = 0

    override func prepareForReuse() {
        super.prepareForReuse()
        known = nil
        measured = nil
    }

    override func preferredLayoutAttributesFitting(_ attributes: UICollectionViewLayoutAttributes) -> UICollectionViewLayoutAttributes {
        if let known, CACurrentMediaTime() < known.until, abs(known.height - attributes.size.height) < 0.5 {
            self.known = nil
            FeedCell.skipped += 1
            return attributes
        }
        known = nil
        if grows == false, let measured, CACurrentMediaTime() - measured.at < 0.2, abs(measured.height - attributes.size.height) < 0.5 {
            self.measured = nil
            FeedCell.skipped += 1
            return attributes
        }
        FeedCell.fitted += 1
        let size = contentView.systemLayoutSizeFitting(
            CGSize(width: attributes.size.width, height: UIView.layoutFittingCompressedSize.height), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
        let fitted = attributes.copy() as! UICollectionViewLayoutAttributes
        fitted.size = CGSize(width: attributes.size.width, height: size.height)
        measured = (size.height, CACurrentMediaTime())
        return fitted
    }
}

/// The collection that says when it laid itself out, so the feed can keep the end in view after each pass.
final class FeedCollectionView: UICollectionView {
    var afterLayout: (() -> Void)?
    /// VoiceOver's three-finger scroll was asked: it moves with an animation of its own, as a drag does, and it is the person's.
    var assistiveScroll: (() -> Void)?

    override func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool {
        assistiveScroll?()
        return super.accessibilityScroll(direction)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        afterLayout?()
    }

    /// The keyboard came or went, or the box or an approval under the feed changed height: the room the rows have moved, and the end is gone to again when the person was at it.
    override func adjustedContentInsetDidChange() {
        super.adjustedContentInsetDidChange()
        afterLayout?()
    }
}
