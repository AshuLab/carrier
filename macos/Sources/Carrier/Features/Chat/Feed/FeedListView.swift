import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The feed's list (docs/adr/app/0112): one column of rows, each a SwiftUI view hosted where `FeedGeometry` says, and only the ones near the screen.
/// Every change of a row, of the window or of where the person is ends in `arrange`, which measures what is on screen and puts it in place in the same pass, so nothing is seen moving into place.
final class FeedListView: NSScrollView {
    let document = FeedDocument()
    let surroundings = FeedSurroundings()
    var report = FeedReport()
    /// Whether new output keeps the end in view: the Follow new output setting.
    var followsOutput = true
    /// When the person sent a message, until it is in the feed: the end is kept in view for it whatever the setting.
    var sent: CFTimeInterval = 0
    private var follows: Bool { followsOutput || CACurrentMediaTime() - sent < 2 }

    var geometry = FeedGeometry()
    var follow = FeedFollow()
    /// The row under the person's eye while the feed does not follow its end.
    var held: FeedPlace?
    var entries: [String: FeedEntry] = [:]
    var hosts: [String: FeedRowHost] = [:]
    /// The room left at the end for what floats over it.
    private(set) var room: CGFloat = 0
    /// Where the feed stands short of its end, though it follows it: what floats came or went, and moved nothing.
    var still: FeedStill?
    var glide: FeedGlide?
    /// The last place, speed and moment the person moved the feed.
    var motion = FeedMotion()
    /// The Mac's Reduce Motion; a test says its own, since the machine it runs on may have it on.
    var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// The row the person pressed, and when: what it grows by next is theirs.
    var pressed: (row: String, at: CFTimeInterval)?
    /// When each row last grew by itself.
    private var grew: [String: CFTimeInterval] = [:]
    var monitor: Any?
    lazy var pill = FeedPillHost(list: self)

    /// What fades the rows out as they go under the header: the system's soft edge is only for SwiftUI's own scroll views.
    private let edge = CAGradientLayer()
    private(set) var placed: CFTimeInterval?
    private var waiting: (entries: [FeedEntry], place: FeedPlace?)?
    private var arranging = false
    private var moving = false
    private var preparing = false
    private var shifts = false
    /// Whether the feed has been there for long enough that what changes is news and not how it opens.
    private var settled: Bool { placed.map { CACurrentMediaTime() - $0 > 0.4 } ?? false }
    private var approval: String?
    private var tail: FeedRow?
    /// Until when an approval card is taken to come with the output that asks for it.
    private var cardComes: CFTimeInterval = 0

    init() {
        super.init(frame: .zero)
        drawsBackground = false
        hasVerticalScroller = true
        autohidesScrollers = true
        automaticallyAdjustsContentInsets = false
        verticalScrollElasticity = .allowed
        documentView = document
        wantsLayer = true
        document.wantsLayer = true
        edge.colors = [0, 1].map { CGColor(gray: 0, alpha: $0) }
        layer?.mask = edge
        document.arrange = { [unowned self] in arrange() }
        document.ordered = { [unowned self] in geometry.ids.compactMap { hosts[$0] } + pill.views }
        contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(boundsMoved), name: NSView.boundsDidChangeNotification, object: contentView)
        setAccessibilityLabel(Copy.chatFeedLabel())
    }

    required init?(coder: NSCoder) { nil }

    /// Every event moves the feed on the main thread, where the rows that come in are made: with the system's own thread for scrolling they would come after it.
    override class var isCompatibleWithResponsiveScrolling: Bool { false }

    // MARK: where things are

    /// Where the screen starts in the feed. The feed is moved under the scroll view and the scroll view's own position is left alone: a wheel that is still turning holds a place of its own to go to, and would undo any other.
    var offset: CGFloat { contentView.bounds.minY - document.frame.minY }
    /// Where what the person sees starts: under the header.
    var seenTop: CGFloat { offset + contentInsets.top }
    /// How much of the feed is seen between the header and the message box.
    var pane: CGFloat { max(1, contentView.bounds.height - contentInsets.top - contentInsets.bottom) }
    var endOffset: CGFloat { end(leaving: room) }
    /// The end without the room: what floats there may cover the last lines, and the person is at the end all the same.
    var restingEnd: CGFloat { end(leaving: 0) }
    private func end(leaving room: CGFloat) -> CGFloat { max(-contentInsets.top, geometry.total + room + contentInsets.bottom - contentView.bounds.height) }
    var isAtEnd: Bool { offset >= restingEnd - FeedFollow.reach }

    func holdHere() { held = geometry.place(at: seenTop, to: seenTop + pane) { entries[$0]?.isRead == true } }

    private func clamped(_ y: CGFloat) -> CGFloat { min(max(y, -contentInsets.top), endOffset) }

    /// Where the feed has to be: at its end, on the glide's way, or with the row the person reads where it was.
    private func wanted() -> CGFloat {
        if let glide { return clamped(glide.offset(in: self)) }
        // past an edge while the person's own scroll bounces: the system brings it back
        if bounces { return offset }
        if follow.following { return still.flatMap { $0.holds(in: geometry) ? clamped(restingEnd + $0.lift) : nil } ?? endOffset }
        guard let held, let y = geometry.offset(for: held) else { return clamped(offset) }
        return clamped(y - contentInsets.top)
    }

    /// The person's own move left the feed past an edge; rows measured since then say nothing about it.
    private var bounces: Bool { motion.turning && motion.past }

    // MARK: rows

    /// Gives the list its rows; the first time it opens at `place`, or at its end.
    func update(_ new: [FeedEntry], opensAt place: FeedPlace?, approval card: String? = nil) {
        let said = new.last(where: \.isRead)?.said
        if let card, card != approval, said != tail { cardComes = CACurrentMediaTime() + 0.5 }
        (approval, tail) = (card, said)
        guard contentView.bounds.width > 0, contentView.bounds.height > 0 else {
            waiting = (new, place)
            return
        }
        let ids = new.map(\.id)
        let first = placed == nil
        let gone = Set(geometry.ids).subtracting(ids)
        let known = Set(geometry.ids)
        let changed = new.filter { entries[$0.id] != $0 }
        guard first || changed.isEmpty == false || ids != geometry.ids else { return }
        let run = runAfterThinking(in: new)
        entries = Dictionary(new.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        let height = geometry.height(of: FeedItem.thinkingId)
        geometry.set(ids: ids)
        if let run {
            hosts[run] = hosts.removeValue(forKey: FeedItem.thinkingId)
            geometry.measure([run: height])
        }
        gone.forEach(drop)
        arranging = true
        for entry in changed where known.contains(entry.id) || entry.id == run {
            if let host = hosts[entry.id] {
                host.show(entry)
                host.layoutSubtreeIfNeeded()
            } else {
                geometry.forgetHeight(of: entry.id)
            }
        }
        arranging = false
        if first {
            guard ids.isEmpty == false else { return }
            placed = CACurrentMediaTime()
            if let place, geometry.top(of: place.row) != nil { (held, follow) = (place, FeedFollow(following: false)) }
        }
        // the rows the first answer of the host brings are the history: they are simply there
        shifts = settled
        arrange()
        if changed.contains(where: { known.contains($0.id) == false && $0.isMessage }) { sent = 0 }
        if first { report.placed() }
    }

    /// The run that takes the place of the card of the agent thinking: it goes on in that card's view, which so sees its work go on or end, and not in a new one that never saw it begin.
    private func runAfterThinking(in new: [FeedEntry]) -> String? {
        guard hosts[FeedItem.thinkingId] != nil, let at = geometry.index(of: FeedItem.thinkingId), at > 0, new.contains(where: \.isThinking) == false,
              let above = new.firstIndex(where: { $0.id == geometry.ids[at - 1] }), above + 1 < new.count else { return nil }
        let next = new[above + 1]
        return next.isWork && geometry.index(of: next.id) == nil ? next.id : nil
    }

    func drop(_ id: String) {
        grew[id] = nil
        hosts.removeValue(forKey: id)?.removeFromSuperview()
    }

    private func host(_ id: String) -> FeedRowHost? {
        if let host = hosts[id] { return host }
        guard let entry = entries[id] else { return nil }
        let host = FeedRowHost(rootView: FeedHostedRow(entry: entry, surroundings: surroundings) { [weak self] row, height in self?.measured(row, height) })
        hosts[id] = host
        host.frame = CGRect(x: 0, y: geometry.top(of: id) ?? 0, width: contentView.bounds.width, height: geometry.height(of: id))
        document.addSubview(host)
        return host
    }

    private func measure(_ id: String) {
        guard let host = host(id) else { return }
        host.setFrameSize(CGSize(width: contentView.bounds.width, height: geometry.height(of: id)))
        host.layoutSubtreeIfNeeded()
        // a row that says nothing new is as tall as it was
        if geometry.isMeasured(id) == false { geometry.measure([id: geometry.height(of: id)]) }
    }

    private func measured(_ id: String, _ height: CGFloat) {
        guard arranging == false else {
            geometry.measure([id: height])
            return
        }
        // found before the change: a new height moves the guesses of the rows that were never measured
        let place = geometry.place(at: seenTop, to: seenTop + pane) { entries[$0]?.isRead == true }
        guard geometry.measure([id: height]) else { return }
        // what the person opened grows downwards from where they pressed
        if let pressed, pressed.row == id, CACurrentMediaTime() - pressed.at < 0.4, entries[id]?.isWritten == false, follow.following {
            follow.letGo()
            held = place
        }
        // a row that grows a step at each frame is unfolding: the ones under it go with its edge, and slide only for what grows at once
        // shortcut: told by the time between two measures, so a frame over 0.1 s in an unfold makes them slide once; tell the list what unfolds if it is ever seen
        let now = CACurrentMediaTime()
        if entries[id]?.isWritten == true || now - (grew[id] ?? 0) > 0.1 { shifts = settled }
        grew[id] = now
        document.needsLayout = true
    }

    // MARK: the pass

    func arrange() {
        guard placed != nil, arranging == false, contentView.bounds.width > 0 else { return }
        arranging = true
        defer { arranging = false }
        let before = shifts && reducesMotion() == false ? places() : nil
        var y = wanted()
        for _ in 0..<12 {
            let missing = geometry.rows(from: y, to: y + contentView.bounds.height).map { geometry.ids[$0] }.filter { hosts[$0] == nil || geometry.isMeasured($0) == false }
            if missing.isEmpty { break }
            missing.forEach(measure)
            y = wanted()
        }
        byItself {
            let frame = CGRect(x: 0, y: abs(y - offset) > 0.01 ? contentView.bounds.minY - y : document.frame.minY, width: contentView.bounds.width, height: max(geometry.total + room, 1))
            if document.frame != frame { document.frame = frame }
            reflectScrolledClipView(contentView)
        }
        motion.offset = offset
        settle()
        if bounces { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.arrange() } }
        for (id, host) in hosts {
            guard let top = geometry.top(of: id) else { continue }
            let frame = CGRect(x: 0, y: top, width: contentView.bounds.width, height: geometry.height(of: id))
            if host.frame != frame { host.frame = frame }
        }
        pill.follow()
        if let before { shift(from: before) }
        shifts = false
        letFarRowsGo()
        tell()
        prepareNearby()
    }

    /// What the pass leaves as the person's place: the end, when the feed got so short that they are at it, or the row they are on.
    private func settle() {
        guard glide == nil else { return }
        if follows == false { follow.letGo() } else if offset >= endOffset - 0.05 { follow.goToEnd() }
        if offset >= endOffset - 0.05 || still?.holds(in: geometry) == false { still = nil }
        if follow.following { held = nil } else if held.flatMap(geometry.offset) == nil { holdHere() }
    }

    /// Moves the feed without it being taken for the person's move.
    func byItself(_ move: () -> Void) {
        let was = moving
        moving = true
        move()
        moving = was
    }

    @objc private func boundsMoved() {
        guard moving == false, placed != nil else { return }
        glide?.stop()
        glide = nil
        motion.moved(to: offset)
        motion.past = offset > endOffset + 0.05 || offset < -contentInsets.top - 0.05
        sent = 0
        if followsOutput { follow.moved(from: motion.before, to: offset, end: endOffset, room: room) } else { follow.letGo() }
        still = standing()
        holdHere()
        arrange()
    }

    override func scrollWheel(with event: NSEvent) {
        motion.wheel = CACurrentMediaTime()
        super.scrollWheel(with: event)
    }

    override func tile() {
        let before = contentView.bounds.size
        byItself { super.tile() }
        guard contentView.bounds.size != before else { return }
        if contentView.bounds.width != before.width { geometry.forgetHeights() }
        if let waiting, contentView.bounds.width > 0, contentView.bounds.height > 0 {
            self.waiting = nil
            update(waiting.entries, opensAt: waiting.place)
        } else {
            arrange()
        }
    }

    override func layout() {
        super.layout()
        let height = max(1, bounds.height)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        edge.frame = bounds
        let (from, to) = (contentInsets.top / height, contentInsets.top * 1.4 / height)
        let flipped = layer?.contentsAreFlipped() == true
        (edge.startPoint, edge.endPoint) = flipped ? (CGPoint(x: 0.5, y: 0), CGPoint(x: 0.5, y: 1)) : (CGPoint(x: 0.5, y: 1), CGPoint(x: 0.5, y: 0))
        edge.locations = [from, to].map { NSNumber(value: $0) }
        CATransaction.commit()
    }

    func cover(top: CGFloat, bottom: CGFloat) {
        guard contentInsets.top != top || contentInsets.bottom != bottom else { return }
        byItself { contentInsets = NSEdgeInsets(top: top, left: 0, bottom: bottom, right: 0) }
        needsLayout = true
        arrange()
    }

    /// Leaves room at the end for what floats over it. What the person sees stays where it is, but as the feed opens and for an approval that comes with new output, which is seen above its card.
    func leave(room new: CGFloat) {
        guard new != room else { return }
        still = settled && CACurrentMediaTime() > cardComes ? standing() : nil
        room = new
        shifts = settled
        arrange()
    }

    private func standing() -> FeedStill? {
        guard follow.following, glide == nil, let row = geometry.place(at: seenTop, to: seenTop + pane)?.row else { return nil }
        return FeedStill(row: row, lift: offset - restingEnd, in: geometry)
    }

    // MARK: rows near the screen

    /// The rows a pane above and below are made and measured before they are reached, a few at each turn of the run loop.
    private func prepareNearby() {
        guard preparing == false, nextNearby() != nil else { return }
        preparing = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            preparing = false
            arranging = true
            let began = CACurrentMediaTime()
            while CACurrentMediaTime() - began < 0.005, let id = nextNearby() { measure(id) }
            arranging = false
            arrange()
        }
    }

    private func nextNearby() -> String? {
        let height = contentView.bounds.height
        let near = geometry.rows(from: offset - height, to: offset + 2 * height).map { geometry.ids[$0] }
        return near.last { hosts[$0] == nil || geometry.isMeasured($0) == false }
    }

    private func letFarRowsGo() {
        let height = contentView.bounds.height
        let kept = Set(geometry.rows(from: offset - 2.5 * height, to: offset + 3.5 * height).map { geometry.ids[$0] })
        let focused = window?.firstResponder as? NSView
        for (id, host) in hosts where kept.contains(id) == false && focused?.isDescendant(of: host) != true { drop(id) }
    }
}
