#if os(macOS) // macOS only: it drives the Mac's `NSView` hosts and `NSWindow` (`LoopHostIOSTests` is the iPhone's)
import AppKit
import CarrierCore
@testable import CarrierUI
import SwiftUI
import Testing

/// A looping motion runs by the rule of the rings (a window that can be seen, Reduce Motion off) and, unlike them, also needs `Viewing` to say someone looks.
@MainActor @Test func glowEdgeTurnsOnlyWhileItMayMove() {
    let view = GlowEdgeView()
    view.frame = NSRect(x: 0, y: 0, width: 200, height: 60)
    view.layout()
    #expect(view.turning == false)
    view.windowVisible = true
    #expect(view.turning && view.breathing == false)
    view.reduceMotion = true
    #expect(view.turning == false)
    view.reduceMotion = false
    view.looking = false
    #expect(view.turning == false)
    view.looking = true
    #expect(view.turning)
}

@MainActor @Test func aWaitingEdgeBreathesInsteadOfTurning() {
    let view = GlowEdgeView()
    view.windowVisible = true
    view.waiting = true
    #expect(view.breathing && view.turning == false)
    view.waiting = false
    #expect(view.turning && view.breathing == false)
}

@MainActor @Test func theDotsOfAMapTravelOnlyWhileItIsSeen() {
    let view = FlowLinesView()
    view.frame = NSRect(x: 0, y: 0, width: 200, height: 60)
    let path = CGMutablePath()
    path.move(to: .zero)
    path.addLine(to: CGPoint(x: 100, y: 20))
    view.show(lines: [FlowLine(path: path, color: .red)], pulse: CGRect(x: 80, y: 10, width: 40, height: 40), pulseColor: .red)
    #expect(view.travelling == 0)
    view.windowVisible = true
    #expect(view.travelling == 2)
    // the same lines in a colour that is never equal to itself make no layer again: doing so is a loop, since it makes SwiftUI update
    let builds = view.builds
    for _ in 0..<3 { view.show(lines: [FlowLine(path: path, color: HostColor.teal.swatch)], pulse: CGRect(x: 80, y: 10, width: 40, height: 40), pulseColor: .red) }
    #expect(view.builds == builds && view.travelling == 2)
    // other lines while it runs travel at once
    view.show(lines: [], pulse: nil, pulseColor: .red)
    #expect(view.travelling == 0)
    view.show(lines: [FlowLine(path: path, color: .red)], pulse: nil, pulseColor: .red)
    #expect(view.travelling == 2)
    view.reduceMotion = true
    #expect(view.travelling == 0)
}

@MainActor @Test func theDotBeatsOnlyWhileItsWindowIsSeen() {
    let view = DotView()
    #expect(view.beating == false)
    view.windowVisible = true
    #expect(view.beating)
    view.reduceMotion = true
    #expect(view.beating == false)
    view.reduceMotion = false
    #expect(view.beating)
    // a popover that closed takes the view out of its window
    view.viewDidMoveToWindow()
    #expect(view.beating == false)
}

private final class LoopProbe { var running = false }

private struct ProbeLoop: ViewModifier {
    let probe: LoopProbe
    func body(content: Content) -> some View { content.onAppear { probe.running = true }.onDisappear { probe.running = false } }
}

/// The loop of an icon is in the view only while it is on and its window is seen: one that stays goes on drawing the window.
@MainActor @Test func theLoopOfAnIconLeavesTheViewWhileItsWindowIsNotSeen() async throws {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 60, height: 60), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let viewing = Viewing()
    let pace = PollPace()
    let probe = LoopProbe()
    func show(on: Bool) -> some View { Glyph(.refresh).modifier(GlyphLoop(on: on, loop: ProbeLoop(probe: probe))).environment(viewing) }
    func see(_ shown: Bool) { viewing.update(appActive: false, windowShown: shown, asleep: false, lowPower: false, pace: pace) }
    func settles(_ running: Bool) async throws -> Bool {
        for _ in 0..<100 where probe.running != running { try await Task.sleep(for: .milliseconds(20)) }
        return probe.running == running
    }
    let host = NSHostingView(rootView: show(on: true))
    window.contentView = host
    window.orderBack(nil)
    defer { window.close() }
    // with Reduce Motion on in the Mac that runs this, no icon ever moves
    let moves = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion == false
    see(true)
    #expect(try await settles(moves))
    see(false)
    #expect(try await settles(false))
    see(true)
    #expect(try await settles(moves))
    host.rootView = show(on: false)
    #expect(try await settles(false))
}

/// The Settings window is kept when it closes, so its pages rest on this saying that it closed.
@MainActor @Test func aWindowThatClosesIsNotSeen() {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 60, height: 60), styleMask: [.titled, .closable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    var said: [Bool] = []
    let watch = WindowVisibility(window) { said.append($0) }
    withExtendedLifetime(watch) { window.close() }
    #expect(said.count >= 2 && said.last == false)
}

@MainActor @Test func aLoopTakesNoClicks() {
    let view = GlowEdgeView()
    view.frame = NSRect(x: 0, y: 0, width: 100, height: 40)
    #expect(view.hitTest(NSPoint(x: 10, y: 10)) == nil)
}

@MainActor @Test func anEdgeWithNoSizeHasNoPathToDraw() {
    let view = GlowEdgeView()
    view.frame = NSRect(x: 0, y: 0, width: 0.5, height: 0.5)
    view.layout()
    view.frame = NSRect(x: 0, y: 0, width: 100, height: 40)
    view.layout()
    #expect(view.layer?.sublayers?.contains { ($0 as? CAShapeLayer)?.path != nil } == true)
}

/// Set again with what it already has, a host does nothing: SwiftUI does it on every update of the view that holds it.
@MainActor @Test func aHostActsOnlyOnAChange() {
    final class Counting: LoopHostView {
        var calls = 0
        override func setRunning(_ on: Bool) { calls += 1 }
    }
    let view = Counting()
    view.windowVisible = true
    view.windowVisible = true
    view.reduceMotion = false
    view.looking = true
    #expect(view.calls == 1)
    view.looking = false
    #expect(view.calls == 2)
}

@MainActor @Test func theSweepStartsAgainWhenTheWidthChangesAndRestsOutsideWhileStill() throws {
    let view = SweepView(tint: .white, period: 2, span: 0.5, from: -0.3, to: 1.3)
    view.frame = NSRect(x: 0, y: 0, width: 100, height: 10)
    view.layout()
    #expect(view.light.position.x == -30 && view.animating == false)
    view.windowVisible = true
    let first = try #require(view.light.animation(forKey: "sweep") as? CABasicAnimation)
    #expect(first.toValue as? CGFloat == 130)
    view.frame = NSRect(x: 0, y: 0, width: 200, height: 10)
    view.layout()
    let second = try #require(view.light.animation(forKey: "sweep") as? CABasicAnimation)
    #expect(second.toValue as? CGFloat == 260)
    view.windowVisible = false
    #expect(view.animating == false)
}

/// The width can change before the view lays out: what runs must be for the width it has when it does.
@MainActor @Test func theSweepFollowsAWidthThatChangesBeforeTheLayout() throws {
    let view = SweepView(tint: .white, period: 2, span: 0.5, from: -0.3, to: 1.3)
    view.frame = NSRect(x: 0, y: 0, width: 100, height: 10)
    view.windowVisible = true
    view.frame = NSRect(x: 0, y: 0, width: 300, height: 10)
    view.reduceMotion = true
    view.reduceMotion = false
    view.layout()
    let sweep = try #require(view.light.animation(forKey: "sweep") as? CABasicAnimation)
    #expect(sweep.toValue as? CGFloat == 390)
}

@MainActor @Test func theSweepWaitsForAWidthAndKeepsItsPlaceInTheCycleWhenItChanges() throws {
    let view = SweepView(tint: .white, period: 2, span: 0.5, from: -0.3, to: 1.3)
    view.windowVisible = true
    #expect(view.animating == false)
    view.frame = NSRect(x: 0, y: 0, width: 100, height: 10)
    view.layout()
    #expect(view.animating)
    Thread.sleep(forTimeInterval: 0.3)
    view.frame = NSRect(x: 0, y: 0, width: 200, height: 10)
    view.layout()
    let sweep = try #require(view.light.animation(forKey: "sweep") as? CABasicAnimation)
    #expect(sweep.timeOffset >= 0.3 && sweep.timeOffset < 2)
}

@MainActor @Test func theSparkFollowsTheSameGating() {
    let view = SparkView(size: 11)
    #expect(view.animating == false)
    view.windowVisible = true
    #expect(view.animating)
    view.reduceMotion = true
    #expect(view.animating == false)
}

@MainActor @Test func theSparkIsAsBigAsTheTextAroundIt() throws {
    let view = SparkView(size: 11)
    view.size = 14
    view.layout()
    let glyph = try #require(view.layer?.sublayers?.first)
    #expect(glyph.bounds.width == 14)
}

/// A loop in a window that closes stops, and the self-test counts it: it is how a loop that outlives its window is found.
@MainActor @Test func aLoopStopsWhenItsWindowClosesAndTheSelfTestSeesIt() {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 40), styleMask: [.titled], backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    let view = SweepView(tint: .white, period: 2, span: 0.5, from: -0.3, to: 1.3)
    view.frame = NSRect(x: 0, y: 0, width: 100, height: 40)
    let before = LoopHostView.counts
    window.contentView?.addSubview(view)
    view.windowVisible = true
    #expect(LoopHostView.counts.onScreen == before.onScreen + 1)
    #expect(LoopHostView.counts.running == before.running + 1)
    NotificationCenter.default.post(name: NSWindow.willCloseNotification, object: window)
    #expect(view.animating == false)
    #expect(LoopHostView.counts.running == before.running)
    view.removeFromSuperview()
}

/// A layer gets no tint from the system: the colours are made again when the appearance changes.
@MainActor @Test func theColoursFollowTheAppearance() throws {
    let dynamic = NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .white : .black }
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 40), styleMask: [.titled], backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    let view = SweepView(tint: dynamic, period: 2, span: 0.5, from: -0.3, to: 1.3)
    window.contentView?.addSubview(view)
    window.appearance = NSAppearance(named: .aqua)
    view.appearance = NSAppearance(named: .aqua)
    let light = (view.light.colors?[1]).map { $0 as! CGColor }
    view.appearance = NSAppearance(named: .darkAqua)
    let dark = (view.light.colors?[1]).map { $0 as! CGColor }
    #expect(light != dark)
    view.removeFromSuperview()
}

// MARK: - Inside SwiftUI

private func find<T: NSView>(_ type: T.Type, in view: NSView) -> T? {
    if let found = view as? T { return found }
    for sub in view.subviews { if let found = find(type, in: sub) { return found } }
    return nil
}

private func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.15)) }

private func host<V: View>(_ content: V) -> NSHostingView<V> {
    let hosting = NSHostingView(rootView: content)
    hosting.frame = NSRect(x: 0, y: 0, width: 200, height: 60)
    hosting.layoutSubtreeIfNeeded()
    settle()
    return hosting
}

/// `Viewing` is read in a body, not in the update of the NSView, so a change of who looks reaches the loop.
@MainActor @Test func aLoopHearsWhenNoOneLooksAnymore() throws {
    let viewing = Viewing()
    viewing.update(appActive: true, windowShown: true, asleep: false, lowPower: false, pace: PollPace())
    let hosting = host(Sweep(tint: .white, period: 2, span: 0.5, from: -0.3, to: 1.3).environment(viewing))
    let sweep = try #require(find(SweepView.self, in: hosting))
    #expect(sweep.looking)
    viewing.update(appActive: true, windowShown: true, asleep: true, lowPower: false, pace: PollPace())
    settle()
    #expect(sweep.looking == false)
    viewing.update(appActive: true, windowShown: true, asleep: false, lowPower: false, pace: PollPace())
    settle()
    #expect(sweep.looking)
}

@MainActor @Test func theGlowAndTheSparkHearItToo() throws {
    let viewing = Viewing()
    viewing.update(appActive: true, windowShown: true, asleep: false, lowPower: false, pace: PollPace())
    let hosting = host(VStack { GlowEdge(color: .red, waiting: false, moves: true); Twinkle() }.environment(viewing))
    let glow = try #require(find(GlowEdgeView.self, in: hosting))
    let spark = try #require(find(SparkView.self, in: hosting))
    #expect(glow.looking && spark.looking)
    viewing.update(appActive: false, windowShown: false, asleep: false, lowPower: false, pace: PollPace())
    settle()
    #expect(glow.looking == false && spark.looking == false)
}

/// `moves` is the caller's say (Reduce Motion included, as `SessionHeaderCluster` documents): the glow does not read the setting itself.
@MainActor @Test func theCallerDecidesWhetherTheGlowMoves() throws {
    let moving = host(GlowEdge(color: .red, waiting: false, moves: true))
    #expect(try #require(find(GlowEdgeView.self, in: moving)).reduceMotion == false)
    let still = host(GlowEdge(color: .red, waiting: false, moves: false))
    #expect(try #require(find(GlowEdgeView.self, in: still)).reduceMotion)
}

// MARK: - The arc against the one it replaced

/// The arc as SwiftUI drew it: the angle of its brightest part on screen, clockwise from the east, from an image of `alpha` over 200 by 120 points.
private func arcAngle(_ image: CGImage) -> Double {
    let (w, h) = (image.width, image.height)
    var data = [UInt8](repeating: 0, count: w * h * 4)
    let context = CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    var (x, y) = (0.0, 0.0)
    for row in 0..<h {
        for column in 0..<w {
            let alpha = Double(data[(row * w + column) * 4 + 3])
            guard alpha > 128 else { continue }
            let angle = atan2(Double(row) - Double(h) / 2, Double(column) - Double(w) / 2)
            x += alpha * cos(angle)
            y += alpha * sin(angle)
        }
    }
    return atan2(y, x) * 180 / .pi
}

/// What `GlowEdge` drew before Core Animation, still: the same gradient at 200°.
private struct SwiftUIArc: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 12).strokeBorder(
            AngularGradient(
                stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 0.62), .init(color: .white.opacity(0.95), location: 0.82),
                        .init(color: .white.opacity(0.4), location: 0.92), .init(color: .clear, location: 1)],
                center: .center, angle: .degrees(200)
            ),
            lineWidth: 1.2
        ).frame(width: 200, height: 120)
    }
}

/// A conic gradient of Core Animation starts 45° from where its end point says: the arc is turned to sit where SwiftUI's did, which a screenshot of both side by side showed.
@MainActor @Test func theStillArcSitsWhereTheSwiftUIOneDid() throws {
    let renderer = ImageRenderer(content: SwiftUIArc())
    renderer.scale = 1
    let expected = arcAngle(try #require(renderer.cgImage))

    let view = GlowEdgeView()
    view.tint = .white
    view.cornerRadius = 12
    view.frame = NSRect(x: 0, y: 0, width: 200, height: 120)
    view.layout()
    let context = try #require(CGContext(data: nil, width: 200, height: 120, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    view.layer?.render(in: context)
    let drawn = arcAngle(try #require(context.makeImage()))
    #expect(abs(drawn - expected) < 8, "the arc is at \(drawn)°, SwiftUI's was at \(expected)°")
}
#endif
