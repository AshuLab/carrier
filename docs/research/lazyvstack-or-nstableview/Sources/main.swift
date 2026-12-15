import AppKit
import SwiftUI

setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments
func value(_ flag: String, _ fallback: String) -> String { args.drop { $0 != flag }.dropFirst().first ?? fallback }

// SpikeList --list swiftui|appkit --scenario open|stream|scrollup|measure|ax --rows N --profile fixture|varied [--window W]
//           [--lazy 0|1] [--anchor 0|1] [--remember 0|1] [--comp none|app|id] [--scrolls n] [--follow explicit|anchor]
// One scenario in one process, so that the memory of one is not in another. It prints lines that start with RESULT.

let listKind = value("--list", "swiftui")
let scenario = value("--scenario", "open")
let rowCount = Int(value("--rows", "2000"))!
let profile = Profile(rawValue: value("--profile", "varied"))!
let windowRows = Int(value("--window", "0")).flatMap { $0 > 0 ? $0 : nil }
var options = SwiftUIOptions()
options.lazy = value("--lazy", "1") == "1"
options.anchorBottom = value("--anchor", "1") == "1"
options.remember = value("--remember", "0") == "1"
options.comp = value("--comp", "none")
options.scrollsToEnd = Int(value("--scrolls", "0"))!
options.startsOnLast = value("--start", "0") == "1"
let seed = UInt64(value("--seed", "42"))!
let followExplicit = value("--follow", "anchor") == "explicit"

let app = NSApplication.shared
app.setActivationPolicy(.regular)

let size = NSSize(width: 1000, height: 720)

@MainActor func p(_ values: [Double], _ q: Double) -> Double {
    guard values.isEmpty == false else { return 0 }
    let s = values.sorted()
    return s[min(s.count - 1, Int(Double(s.count) * q))]
}
func f(_ x: Double) -> String { String(format: "%.1f", x) }

@MainActor final class Harness {
    let window: NSWindow
    let container = NSView(frame: NSRect(origin: .zero, size: size))
    let probe = Probe()
    let sui = SwiftUIListController()
    let ak = AppKitList()
    var all: [Row]
    var isSwiftUI: Bool { listKind == "swiftui" }

    init() {
        window = NSWindow(contentRect: NSRect(origin: NSPoint(x: 100, y: 100), size: size), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.contentView = container
        window.level = .floating
        window.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps: true)
        all = makeRows(rowCount, profile, seed: seed)
        probe.start()
        if ProcessInfo.processInfo.environment["ROWS"] != nil { for r in all.suffix(12) { print("row \(r.id) \(r.kind) lines=\(r.lines.count) chars=\(r.attributed?.length ?? 0)") } }
    }

    /// A scroll of the wheel over the list, as a trackpad makes it, through the window's own event path.
    func wheel(_ dy: Int32) {
        let at = NSPoint(x: window.frame.midX, y: window.frame.midY)
        guard let cg = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: dy, wheel2: 0, wheel3: 0) else { return }
        cg.location = CGPoint(x: at.x, y: NSScreen.screens[0].frame.height - at.y)
        guard let event = NSEvent(cgEvent: cg) else { return }
        window.sendEvent(event)
    }

    func sleep(_ ms: Double) async { try? await Task.sleep(for: .milliseconds(ms)) }

    var scrollView: NSScrollView? { isSwiftUI ? sui.scroll : ak.scroll }

    /// Heights as if kept from an earlier opening (what `remember` gives the rows), measured outside the timed part.
    func remembered() {
        let measurer = Measurer()
        for row in all { sui.model.known[row.id] = measurer.height(of: row, width: size.width) }
    }

    /// The click: the list is made and given its rows. Returns when nothing has moved for 700 ms.
    func open(rows: [Row], tracking: Bool = false) async {
        if isSwiftUI {
            sui.model.options = options
            sui.model.tracking = tracking
            if options.remember { remembered() }
            sui.host.frame = container.bounds
            sui.host.autoresizingMask = [.width, .height]
            container.addSubview(sui.host)
            await sleep(400)
            probe.scroll = { [unowned self] in sui.scroll }
            probe.lastRealized = { [unowned self] in sui.model.lastRealized }
            probe.realized = { [unowned self] in sui.model.realized }
            probe.anchorY = { [unowned self] in sui.anchorY() }
            probe.arm()
            sui.show(rows)
            if options.scrollsToEnd > 0 {
                Task { @MainActor in
                    for delay in [0.0, 90, 220].prefix(options.scrollsToEnd) { await sleep(delay); sui.model.position.scrollTo(edge: .bottom) }
                }
            }
        } else {
            ak.scroll.frame = container.bounds
            ak.scroll.autoresizingMask = [.width, .height]
            await sleep(400)
            probe.scroll = { [unowned self] in ak.scroll }
            probe.lastRealized = { [unowned self] in ak.lastRealized }
            probe.realized = { [unowned self] in ak.table.rows(in: ak.table.visibleRect).length }
            probe.anchorY = { [unowned self] in watched.flatMap { ak.y(of: $0) } }
            probe.arm()
            container.addSubview(ak.scroll)
            ak.show(rows, window: nil, viewport: size.height)
        }
        await settle()
        if let path = args.drop(while: { $0 != "--shot" }).dropFirst().first {
            let shot = Process()
            shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            shot.arguments = ["-x", "-l", "\(window.windowNumber)", path]
            try? shot.run()
            shot.waitUntilExit()
        }
    }

    var watched: Int?

    func settle() async {
        var lastChange = 0.0
        var prev: Tick?
        while true {
            await sleep(30)
            let t = now() - probe.t0
            if let k = probe.ticks.last {
                if prev == nil || prev!.offset != k.offset || prev!.doc != k.doc || prev!.lastRealized != k.lastRealized { lastChange = k.t }
                prev = k
            }
            if t > 1200 && t - lastChange > 700 { break }
            if t > 9000 { break }
        }
    }

    func report(_ name: String, _ fields: [(String, String)]) {
        print("RESULT scenario=\(name) list=\(listKind) rows=\(rowCount) profile=\(profile.rawValue) seed=\(seed) window=\(windowRows ?? 0) lazy=\(options.lazy ? 1 : 0) anchor=\(options.anchorBottom ? 1 : 0) remember=\(options.remember ? 1 : 0) comp=\(options.comp) scrolls=\(options.scrollsToEnd) " + fields.map { "\($0.0)=\($0.1)" }.joined(separator: " "))
    }

    func load() -> String { (try? String(contentsOfFile: "/proc/loadavg", encoding: .utf8)) ?? "" }

    // MARK: open

    func runOpen() async {
        let rows = windowRows.map { Array(all.suffix($0)) } ?? all
        await open(rows: rows)
        if ProcessInfo.processInfo.environment["DUMP"] != nil { for k in probe.ticks.prefix(60) { print("tick t=\(f(k.t)) off=\(f(Double(k.offset))) doc=\(f(Double(k.doc))) gap=\(f(Double(k.gap))) last=\(k.lastRealized) realized=\(k.realized)") } }
        let e = probe.endTimes()
        let last = probe.ticks.last
        let end = e.stable ?? last?.t ?? 0
        report("open", [
            ("firstRowMs", f(e.firstRows ?? -1)), ("endFirstMs", f(e.first ?? -1)), ("endStableMs", f(e.stable ?? -1)), ("outAfterFirst", "\(e.outAfterFirst)"),
            ("busyToStableMs", f(probe.busyTime(to: end))), ("ticksToStable", "\(probe.ticks.filter { $0.t <= end }.count)"),
            ("finalGap", f(Double(last?.gap ?? -1))), ("doc", f(Double(last?.doc ?? 0))),
            ("realized", "\(isSwiftUI ? sui.model.realized : ak.madeCells)"), ("ids", isSwiftUI ? sui.model.ids.map(String.init).joined(separator: ",") : "-"), ("visibleRows", "\(ak.table.rows(in: ak.table.visibleRect))"), ("measures", "\(isSwiftUI ? 0 : ak.measures)"), ("measureMs", f(ak.measureMs)),
            ("layouts", "\(TextHeights.shared.layouts)"), ("footprintMB", f(footprintMB()))
        ])
    }

    // MARK: a streamed message

    func runStream() async {
        var rows = Array(all.suffix(windowRows ?? 100))
        var rng = Rng(state: 7)
        let base = agentText(paragraphs: 2, words: 20...30, &rng)
        let state = StreamState(base)
        let lastRow = Row(id: rows.last!.id, kind: .agent, lines: [], attributed: base, stream: state)
        rows[rows.count - 1] = lastRow
        await open(rows: rows)
        let n = 100
        var texts: [NSAttributedString] = []
        let tail = NSMutableAttributedString(attributedString: base)
        for _ in 0..<n {
            tail.append(NSAttributedString(string: " " + sentence(&rng, 7), attributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.labelColor]))
            texts.append(NSAttributedString(attributedString: tail))
        }
        probe.arm()
        var starts: [Double] = []
        for i in 0..<n {
            starts.append(now() - probe.t0)
            state.text = texts[i]
            if isSwiftUI {
                if followExplicit { sui.model.position.scrollTo(edge: .bottom) }
            } else {
                ak.rowChanged(at: ak.rows.count - 1)
            }
            await sleep(25)
        }
        await sleep(300)
        let per = starts.map { probe.busyTime(from: $0, to: $0 + 25) }
        let gaps = probe.ticks.map { abs($0.gap) }
        report("stream", [
            ("updates", "\(n)"), ("busyP50Ms", f(p(per, 0.5))), ("busyP95Ms", f(p(per, 0.95))), ("busyMaxMs", f(per.max() ?? 0)),
            ("ticksOutOfPlace", "\(gaps.filter { $0 > 1 }.count)"), ("maxGap", f(gaps.max() ?? 0)), ("finalGap", f(Double(probe.ticks.last?.gap ?? -1))),
            ("chars", "\(texts.last!.length)"), ("footprintMB", f(footprintMB()))
        ])
    }

    // MARK: scrolling up while older rows are put in front

    /// The rows in view and where they are, to see whether the content moves by something other than the scroll.
    func rowsInView() -> [Int: CGFloat] {
        if isSwiftUI { return Dictionary(uniqueKeysWithValues: sui.model.visible.compactMap { id in sui.model.positions[id].map { (id, $0) } }) }
        let v = ak.table.rows(in: ak.table.visibleRect)
        return Dictionary(uniqueKeysWithValues: (v.location..<v.upperBound).compactMap { i in ak.y(of: ak.rows[i].id).map { (ak.rows[i].id, $0) } })
    }

    func runScrollUp() async {
        let window = windowRows ?? 100
        var shown = Array(all.suffix(window))
        var older = Array(all.dropLast(window))
        await open(rows: shown, tracking: true)
        var jumps = 0, frames = 0, maxJump = 0.0
        var devs: [Double] = [], finals: [Double] = [], bad: [Double] = [], settles: [Double] = [], hitches: [Double] = []
        for _ in 0..<6 {
            guard let sv = scrollView else { break }
            var steps = 0
            while sv.contentView.bounds.origin.y > 40, steps < 600 {
                steps += 1
                let before = rowsInView()
                wheel(48)
                await sleep(16)
                let after = rowsInView()
                let moves = after.compactMap { id, y in before[id].map { Double(y - $0) } }
                if moves.count >= 2 {
                    frames += 1
                    let typical = p(moves, 0.5)
                    let off = moves.map { abs($0 - typical) }.max() ?? 0
                    if off > 8 { jumps += 1; maxJump = max(maxJump, off) }
                }
            }
            if ProcessInfo.processInfo.environment["DUMP"] != nil { print("scrolled \(steps) steps, offset \(sv.contentView.bounds.origin.y)") }
            await sleep(150)
            let page = Array(older.suffix(100))
            older.removeLast(page.count)
            let anchor = isSwiftUI ? sui.anchorCandidate() : ak.anchorCandidate()
            watched = anchor
            sui.model.watch = anchor
            sui.model.anchorId = anchor
            let before = isSwiftUI ? sui.anchorY() : anchor.flatMap { ak.y(of: $0) }
            probe.arm()
            if isSwiftUI { sui.prepend(page, anchor: anchor) } else { ak.prepend(page) }
            shown.insert(contentsOf: page, at: 0)
            for _ in 0..<125 { await sleep(4) }
            guard let y0 = before else { print("no anchor"); continue }
            let ys = probe.ticks.compactMap { $0.anchorY }.map { abs(Double($0 - y0)) }
            devs.append(ys.max() ?? -1)
            finals.append(ys.last ?? -1)
            bad.append(Double(ys.filter { $0 > 1.5 }.count))
            let lastBad = probe.ticks.last(where: { ($0.anchorY).map { abs(Double($0 - y0)) > 1.5 } ?? false })?.t ?? 0
            settles.append(lastBad)
            hitches.append(probe.busy.map { $0.end - $0.start }.max() ?? 0)
        }
        report("scrollup", [
            ("scrollFrames", "\(frames)"), ("jumpsWhileScrolling", "\(jumps)"), ("maxJumpPx", f(maxJump)), ("pages", "\(devs.count)"), ("maxDevPx", f(devs.max() ?? -1)), ("finalDevPxMax", f(finals.max() ?? -1)), ("badTicksMedian", f(p(bad, 0.5))), ("badTicksMax", f(bad.max() ?? 0)),
            ("lastBadMsMax", f(settles.max() ?? 0)), ("maxTurnMs", f(hitches.max() ?? 0)), ("rowsNow", "\(shown.count)"), ("footprintMB", f(footprintMB()))
        ])
    }

    // MARK: what it costs to know a height

    func runMeasure() {
        let rows = Array(all.prefix(600))
        let measurer = Measurer()
        var perKind: [String: [Double]] = [:], textOnly: [Double] = []
        for row in rows {
            let t = now()
            _ = measurer.height(of: row, width: size.width)
            perKind["\(row.kind)", default: []].append(now() - t)
            if let a = row.attributed {
                let t2 = now()
                _ = TextHeights.shared.height(of: a, id: nil, width: 720)
                textOnly.append(now() - t2)
            }
        }
        let allTimes = perKind.values.flatMap { $0 }
        report("measure", [("n", "\(rows.count)"), ("hostedP50Ms", f(p(allTimes, 0.5) )), ("hostedP95Ms", f(p(allTimes, 0.95))), ("hostedMeanMs", f(allTimes.reduce(0, +) / Double(allTimes.count))),
                           ("agentTextOnlyP50Ms", f(p(textOnly, 0.5))), ("agentHostedP50Ms", f(p(perKind["agent"] ?? [], 0.5))), ("toolsHostedP50Ms", f(p(perKind["tools"] ?? [], 0.5))), ("userHostedP50Ms", f(p(perKind["user"] ?? [], 0.5)))])
    }

    // MARK: what the system sees

    func runAX() async {
        await open(rows: windowRows.map { Array(all.suffix($0)) } ?? all)
        func count(_ e: Any, depth: Int = 0) -> Int {
            guard depth < 12, let el = e as? NSAccessibilityProtocol else { return 1 }
            let kids: [Any] = el.accessibilityChildren() ?? []
            return 1 + kids.reduce(0) { $0 + count($1, depth: depth + 1) }
        }
        let sv = scrollView
        let hostCount = sv.map { count($0 as Any) } ?? -1
        let rowsAX = isSwiftUI ? -1 : (ak.table.accessibilityRows()?.count ?? -1)
        let scroller = sv?.verticalScroller
        report("ax", [("axElements", "\(hostCount)"), ("axTableRows", "\(rowsAX)"), ("rowsLive", "\(sv?.documentView?.subviews.count ?? -1)"),
                      ("scrollerKnob", f(Double(scroller?.knobProportion ?? -1))), ("scrollerStyle", "\(sv?.scrollerStyle.rawValue ?? -1)"), ("hasScroller", "\(sv?.hasVerticalScroller ?? false)"),
                      ("docH", f(Double(sv?.documentView?.frame.height ?? 0)))])
    }
}

MainActor.assumeIsolated {
    let h = Harness()
    Task { @MainActor in
        switch scenario {
        case "open": await h.runOpen()
        case "stream": await h.runStream()
        case "scrollup": await h.runScrollUp()
        case "measure": h.runMeasure()
        case "ax": await h.runAX()
        default: print("unknown scenario")
        }
        exit(0)
    }
}
app.run()
