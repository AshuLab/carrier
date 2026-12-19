import CarrierCore
import os
import QuartzCore
import UIKit

/// What the feed measures of itself in fixture mode: the time of each frame while it is scrolled by a script, and how long a session takes to show its end. The numbers go to the log (`FEED ...`) and to a file in the app's temporary folder
/// (`feed-meter.txt`), which is how a run is read from outside the Simulator. It reads nothing when nothing asks (`--fixture-feed-scroll`), and the one display link it makes runs only while it records.
@MainActor final class FeedMeter {
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var frames: [Double] = []
    private var step: ((Double) -> Bool)?
    private var label = ""
    private var cells = 0
    private var scrolls = 0
    private var finished: (() -> Void)?
    /// When the screen began to open the session, for the time it took to show its end.
    nonisolated(unsafe) static var opening: CFTimeInterval = 0

    static var file: URL { URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("feed-meter.txt") }

    static func write(_ line: String) {
        NSLog("FEED %@", line)
        let data = Data((line + "\n").utf8)
        if let handle = try? FileHandle(forWritingTo: file) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: file)
        }
    }

    func cell() { cells += 1 }
    func scrolled() { scrolls += 1 }

    /// The first rows are in place: the time from the screen's start.
    func placed(rows: Int) {
        guard Self.opening > 0 else { return }
        let drawn = CACurrentMediaTime()
        // the end is shown when the next frame is: that is what the person sees
        DispatchQueue.main.async {
            DispatchQueue.main.async { Self.write(String(format: "open rows=%d placed=%.0fms shown=%.0fms", rows, (drawn - Self.opening) * 1000, (CACurrentMediaTime() - Self.opening) * 1000)) }
        }
    }

    /// Rows went in and the feed was not following: how far the row the person looked at moved (it should not).
    func kept(_ anchor: (id: String, distance: CGFloat), added: Int, in feed: FeedController, took: Double) {
        guard Self.opening > 0, added > 0, let now = feed.distance(of: anchor.id) else { return }
        Self.write(String(format: "kept +%d rows, the row on screen moved %.1fpt, applied in %.1fms", added, now - anchor.distance, took * 1000))
    }

    /// Records the frames while `step` drives the scroll: it is told the seconds since the last frame and says whether to go on.
    func record(_ label: String, step: @escaping (Double) -> Bool, finished: @escaping () -> Void) {
        self.label = label
        self.step = step
        self.finished = finished
        frames = []
        FeedCell.fitted = 0
        FeedCell.skipped = 0
        cells = 0
        scrolls = 0
        last = 0
        let link = CADisplayLink(target: Ticker(self), selector: #selector(Ticker.tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    fileprivate func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        let dt = last == 0 ? link.duration : now - last
        if last != 0 { frames.append(dt * 1000) }
        last = now
        guard let step, step(dt) else {
            link.invalidate()
            self.link = nil
            self.step = nil
            summary()
            finished?()
            return
        }
    }

    /// The frames of a run: how long each took (the display link's own gap), and how many were longer than they should be.
    private func summary() {
        guard frames.count > 2 else { return }
        let sorted = frames.sorted()
        func at(_ share: Double) -> Double { sorted[min(sorted.count - 1, Int(Double(sorted.count) * share))] }
        let nominal = sorted[sorted.count / 2]
        // a hitch is a frame over one and a half times the usual one, and it is as long as what it went over
        let hitches = frames.filter { $0 > nominal * 1.5 }
        let lost = hitches.reduce(0) { $0 + ($1 - nominal) }
        Self.write(String(
            format: "%@ frames=%d median=%.1fms p95=%.1fms p99=%.1fms max=%.1fms hitches=%d lost=%.0fms cells=%d scrolls=%d fitted=%d skipped=%d", label, frames.count, nominal, at(0.95), at(0.99), sorted.last ?? 0, hitches.count, lost, cells, scrolls, FeedCell.fitted, FeedCell.skipped))
    }
}

@MainActor private final class Ticker: NSObject {
    private weak var meter: FeedMeter?

    init(_ meter: FeedMeter) { self.meter = meter }

    @objc func tick(_ link: CADisplayLink) { meter?.tick(link) }
}
