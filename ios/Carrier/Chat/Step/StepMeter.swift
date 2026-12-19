import CarrierCore
import os
import QuartzCore
import UIKit

/// What the step's view measures of itself in fixture mode: how long it took to show the text after the tap, the time of each frame while a script scrolls it, and how long a find took. The numbers go to the log (`STEP ...`) and to `step-meter.txt` in the app's temporary folder,
/// which is how a run is read from outside the Simulator. Nothing here runs unless a fixture flag asks for it.
@MainActor enum StepMeter {
    /// When the screen was asked for, for the time it took to show the text.
    nonisolated(unsafe) static var opening: CFTimeInterval = 0
    private static var scrollEvents = 0
    private static var recorder: Recorder?

    static var file: URL { URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("step-meter.txt") }

    static func write(_ line: String) {
        NSLog("STEP %@", line)
        let data = Data((line + "\n").utf8)
        if let handle = try? FileHandle(forWritingTo: file) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: file)
        }
    }

    /// Counted while a run records: how many times the view was told it scrolled.
    static func scrolled() { scrollEvents += 1 }

    /// The text is on screen: the time from the tap to the frame after it was drawn.
    static func shown(lines: Int) {
        guard opening > 0 else { return }
        let drawn = CACurrentMediaTime()
        DispatchQueue.main.async {
            DispatchQueue.main.async {
                write(String(format: "open lines=%d built=%.0fms shown=%.0fms", lines, (drawn - opening) * 1000, (CACurrentMediaTime() - opening) * 1000))
                opening = 0
            }
        }
    }

    /// Records the frames while `step` drives the scroll: it is told the seconds since the last frame and says whether to go on.
    static func record(_ label: String, step: @escaping (Double) -> Bool, finished: @escaping () -> Void) {
        scrollEvents = 0
        let recorder = Recorder(label: label, step: step, finished: finished)
        self.recorder = recorder
        recorder.start()
    }

    fileprivate static func ended(_ recorder: Recorder) {
        if self.recorder === recorder { self.recorder = nil }
    }

    fileprivate static var scrolls: Int { scrollEvents }

    @MainActor fileprivate final class Recorder: NSObject {
        let label: String
        let step: (Double) -> Bool
        let finished: () -> Void
        var link: CADisplayLink?
        var last: CFTimeInterval = 0
        var frames: [Double] = []

        init(label: String, step: @escaping (Double) -> Bool, finished: @escaping () -> Void) {
            (self.label, self.step, self.finished) = (label, step, finished)
        }

        func start() {
            let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        @objc func tick(_ link: CADisplayLink) {
            let now = link.timestamp
            let dt = last == 0 ? link.duration : now - last
            if last != 0 { frames.append(dt * 1000) }
            last = now
            guard step(dt) else {
                link.invalidate()
                self.link = nil
                summary()
                StepMeter.ended(self)
                finished()
                return
            }
        }

        /// The frames of a run: how long each took (the display link's own gap), and how many were longer than they should be.
        private func summary() {
            guard frames.count > 2 else { return }
            let sorted = frames.sorted()
            func at(_ share: Double) -> Double { sorted[min(sorted.count - 1, Int(Double(sorted.count) * share))] }
            let nominal = sorted[sorted.count / 2]
            let hitches = frames.filter { $0 > nominal * 1.5 }
            let lost = hitches.reduce(0) { $0 + ($1 - nominal) }
            StepMeter.write(String(
                format: "%@ frames=%d median=%.1fms p95=%.1fms p99=%.1fms max=%.1fms hitches=%d lost=%.0fms scrolls=%d", label, frames.count, nominal, at(0.95), at(0.99), sorted.last ?? 0, hitches.count, lost, StepMeter.scrolls))
        }
    }
}

/// What fixture mode's launch arguments ask of the step's view, with no tapping (documented in `docs/ios/chat.md`):
/// `--fixture-detail <big|long|failed|cut|diff|live>` opens that step of the session "Step detail"; `--fixture-detail-find <text>` writes it in the find bar, `--fixture-detail-next <n>` goes to the next match n times;
/// `--fixture-detail-line <n>` scrolls to line n; `--fixture-detail-scroll <points a second>` takes the text from its top to its end and back and records the frames; `--fixture-detail-grow` shows a text that grows by itself, like a step that is still writing.
struct StepFixture {
    let detail: String?
    let find: String?
    let next: Int
    let line: Int?
    let scroll: CGFloat?
    let grow: Bool

    /// Nil outside fixture mode.
    static let current: StepFixture? = {
        let arguments = CommandLine.arguments
        guard arguments.contains("--fixture") else { return nil }
        func value(_ flag: String) -> String? { arguments.firstIndex(of: flag).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil } }
        return StepFixture(
            detail: value("--fixture-detail"), find: value("--fixture-detail-find"), next: value("--fixture-detail-next").flatMap(Int.init) ?? 0, line: value("--fixture-detail-line").flatMap(Int.init),
            scroll: value("--fixture-detail-scroll").flatMap(Double.init).map { CGFloat($0) }, grow: arguments.contains("--fixture-detail-grow"))
    }()
}
