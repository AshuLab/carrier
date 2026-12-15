import AppKit

func now() -> Double { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e6 }

func footprintMB() -> Double {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
    return Double(info.phys_footprint) / 1_048_576
}

func findScrollView(_ view: NSView) -> NSScrollView? {
    if let scroll = view as? NSScrollView { return scroll }
    for sub in view.subviews { if let found = findScrollView(sub) { return found } }
    return nil
}

struct Tick {
    var t: Double
    var offset: CGFloat
    var doc: CGFloat
    var viewport: CGFloat
    var lastRealized: Bool
    var realized: Int
    var anchorY: CGFloat?
    /// How far the bottom of the document is from the bottom of the view; 0 is the end in place.
    var gap: CGFloat { doc - (offset + viewport) }
}

/// Samples the list after every turn of the main run loop, after Core Animation has committed it (so each sample is a frame that could have been seen), and adds
/// up the time the main thread was busy between waking and sleeping.
@MainActor final class Probe {
    var t0 = 0.0
    var ticks: [Tick] = []
    var busy: [(start: Double, end: Double)] = []
    var scroll: () -> NSScrollView? = { nil }
    var lastRealized: () -> Bool = { false }
    var realized: () -> Int = { 0 }
    var anchorY: () -> CGFloat? = { nil }
    var recording = false
    private var woke = 0.0
    private var observer: CFRunLoopObserver?

    func start() {
        let mask = CFRunLoopActivity.afterWaiting.rawValue | CFRunLoopActivity.beforeWaiting.rawValue
        observer = CFRunLoopObserverCreateWithHandler(nil, mask, true, 3_000_000) { [unowned self] _, activity in
            MainActor.assumeIsolated {
                let t = now()
                if activity == .afterWaiting { woke = t; return }
                guard recording else { return }
                busy.append((woke, t))
                guard let sv = scroll(), let doc = sv.documentView else { return }
                ticks.append(Tick(t: t - t0, offset: sv.contentView.bounds.origin.y, doc: doc.frame.height, viewport: sv.contentView.bounds.height, lastRealized: lastRealized(), realized: realized(), anchorY: anchorY()))
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }

    func arm() { ticks = []; busy = []; t0 = now(); recording = true }

    /// The main thread's busy time between two moments, in ms (relative to `t0`).
    func busyTime(from a: Double = 0, to b: Double = .infinity) -> Double {
        busy.reduce(0) { sum, span in
            let s = max(span.start - t0, a), e = min(span.end - t0, b)
            return e > s ? sum + (e - s) : sum
        }
    }

    /// First tick with the end in place and the last row made, and the start of the last unbroken run of such ticks.
    func endTimes() -> (first: Double?, stable: Double?, outAfterFirst: Int, firstRows: Double?) {
        func placed(_ k: Tick) -> Bool { k.lastRealized && abs(k.gap) <= 1 }
        let first = ticks.first(where: placed)
        var stableIndex: Int?
        for i in stride(from: ticks.count - 1, through: 0, by: -1) { if placed(ticks[i]) { stableIndex = i } else { break } }
        let out = first.map { f in ticks.filter { $0.t > f.t && placed($0) == false }.count } ?? 0
        return (first?.t, stableIndex.map { ticks[$0].t }, out, ticks.first(where: { $0.realized > 0 })?.t)
    }
}
