import AppKit
import CarrierCore
import CarrierUI

/// What the list tells the conversation.
struct FeedReport {
    /// The feed is in place for the first time.
    var placed: () -> Void = {}
    /// The rows on screen and whether the end is; told only when either changes.
    var seen: (Set<String>, Bool) -> Void = { _, _ in }
    /// Where the person is, to open the session there again; nil at the end.
    var place: (FeedPlace?) -> Void = { _ in }
    /// Older rows are to be read.
    var nearTop: () -> Void = {}
}

/// How the person moves the feed: where it was and is, how fast it goes up, and when they last turned the wheel.
struct FeedMotion {
    var offset: CGFloat = 0
    private(set) var before: CGFloat = 0
    private(set) var upwards: CGFloat = 0
    private var at: CFTimeInterval = 0
    var wheel: CFTimeInterval = 0
    var past = false

    var turning: Bool { CACurrentMediaTime() - wheel < 0.25 }
    var speed: CGFloat { CACurrentMediaTime() - at < 0.2 ? upwards : 0 }

    mutating func moved(to new: CGFloat) {
        let now = CACurrentMediaTime()
        upwards = now - at < 0.2 ? (offset - new) / max(now - at, 1.0 / 240) : 0
        (before, offset, at) = (offset, new, now)
    }
}

/// A move of the feed to a place, eased; the place is found again at each frame, as the rows on the way are measured.
@MainActor final class FeedGlide {
    enum Target: Equatable {
        case end
        case top(String)
        case middle(String)
    }

    let target: Target
    private var distance: CGFloat = 0
    private var began: CFTimeInterval = 0
    private var link: CADisplayLink?
    private static let lasts: CFTimeInterval = 0.38

    init(to target: Target) { self.target = target }

    func start(in list: FeedListView, from offset: CGFloat) {
        distance = place(in: list) - offset
        began = CACurrentMediaTime()
        let link = list.displayLink(target: self, selector: #selector(step))
        link.add(to: .main, forMode: .common)
        self.link = link
        self.list = list
    }

    private weak var list: FeedListView?

    func stop() {
        link?.invalidate()
        link = nil
    }

    /// A frame of the way. The display's clock calls it; a test does it too, since that clock stops while the screen is off.
    @objc func step() {
        guard let list, list.window != nil else { return stop() }
        if CACurrentMediaTime() - began >= Self.lasts { list.glided(self) } else { list.arrange() }
    }

    func place(in list: FeedListView) -> CGFloat {
        switch target {
        case .end: return list.endOffset
        case .top(let row): return (list.geometry.top(of: row) ?? 0) - list.contentInsets.top - Tokens.Space.s16
        case .middle(let row): return (list.geometry.top(of: row) ?? 0) - list.contentInsets.top - max(Tokens.Space.s16, (list.pane - list.geometry.height(of: row)) / 2)
        }
    }

    func offset(in list: FeedListView) -> CGFloat {
        let left = 1 - min(1, max(0, (CACurrentMediaTime() - began) / Self.lasts))
        return place(in: list) - distance * left * left * left
    }
}

extension FeedListView {
    var reducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    // MARK: going somewhere

    /// Takes the feed to a place with a glide: from far away it starts a pane short of it, and with Reduce Motion it is there at once.
    func go(to target: FeedGlide.Target) {
        guard placed != nil else { return }
        if case .top(let row) = target, geometry.top(of: row) == nil { return }
        if case .middle(let row) = target, geometry.top(of: row) == nil { return }
        glide?.stop()
        still = nil
        let next = FeedGlide(to: target)
        let place = next.place(in: self)
        guard reducesMotion == false, abs(place - offset) > 1 else {
            glide = next
            return glided(next)
        }
        glide = next
        let far = contentView.bounds.height
        next.start(in: self, from: abs(place - offset) > 2 * far ? place - (place > offset ? far : -far) : offset)
    }

    func glided(_ done: FeedGlide) {
        done.stop()
        // the rows at the place are measured before it is taken for good
        arrange()
        glide = nil
        if done.target == .end { follow.goToEnd() } else {
            follow.letGo()
            holdHere()
        }
        arrange()
    }

    // MARK: what the person sees

    func tell() {
        let ids = geometry.rows(from: seenTop, to: seenTop + pane).map { geometry.ids[$0] }
        report.seen(Set(ids), isAtEnd)
        report.place(follow.following ? nil : held)
        if seenTop < olderReach(pane: pane, speed: motion.speed) { report.nearTop() }
    }

    /// Where the rows on screen are, from the top of the screen.
    func places() -> [String: CGFloat] {
        let margin = contentView.bounds.height
        let near = geometry.rows(from: offset - margin, to: offset + 2 * margin).map { geometry.ids[$0] }
        return Dictionary(uniqueKeysWithValues: near.compactMap { id in hosts[id].map { (id, $0.frame.minY - motion.offset) } })
    }

    /// The rows are where they go already; they are drawn coming from where they were, and a new one at the end with the row over it, fading in.
    func shift(from before: [String: CGFloat]) {
        let near = geometry.rows(from: offset - pane, to: offset + 2 * pane)
        let last = near.last { before[geometry.ids[$0]] != nil }
        var slideAbove: CGFloat = 0
        for index in near {
            let id = geometry.ids[index]
            guard let host = hosts[id], let layer = host.layer else { continue }
            var moved: CGFloat = 0
            if let was = before[id] {
                moved = was - (host.frame.minY - offset)
                // a row that was still sliding goes on with it, and so does the new one under it
                slideAbove = moved + (layer.presentation()?.transform.m42 ?? 0)
            } else if let last, index > last {
                moved = slideAbove
                if entries[id]?.fadesIn == true {
                    let fade = CABasicAnimation(keyPath: "opacity")
                    (fade.fromValue, fade.toValue, fade.duration) = (0, 1, 0.28)
                    layer.add(fade, forKey: nil)
                }
            }
            guard abs(moved) > 0.5, abs(moved) < contentView.bounds.height else { continue }
            let slide = CABasicAnimation(keyPath: "transform.translation.y")
            (slide.fromValue, slide.toValue, slide.isAdditive) = (moved, 0, true)
            slide.duration = 0.24
            slide.timingFunction = CAMediaTimingFunction(name: .easeOut)
            layer.add(slide, forKey: nil)
        }
    }

    // MARK: the person's press

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        guard window != nil else {
            glide?.stop()
            glide = nil
            return
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            MainActor.assumeIsolated { self?.pressed(by: event) }
            return event
        }
    }

    private func pressed(by event: NSEvent) {
        guard event.window === window else { return }
        let point = document.convert(event.locationInWindow, from: nil)
        guard document.visibleRect.contains(point) else { return }
        pressed = hosts.first { $0.value.frame.contains(point) }.map { ($0.key, CACurrentMediaTime()) }
    }
}
