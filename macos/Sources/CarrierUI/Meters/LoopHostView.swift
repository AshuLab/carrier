import AppKit
import CarrierCore
import QuartzCore
import SwiftUI

/// The AppKit side of a motion that loops: its layers are made once and the render server runs the animation, so nothing in the app ticks it. A SwiftUI
/// `TimelineView` evaluates its body every frame and walks the attribute graph each time; this does neither. It runs by the rule of the rings: the window
/// can be seen (and `Viewing` says someone looks) and Reduce Motion is off. Otherwise the layers show their still state.
class LoopHostView: NSView {
    private static let live = NSHashTable<LoopHostView>.weakObjects()
    /// The same cap as the rings': uncapped, the render server recomposes at the display's rate.
    static let frameRate = CAFrameRateRange(minimum: 20, maximum: 20, preferred: 20)
    private var observers: [NSObjectProtocol] = []

    var windowVisible = false { didSet { refresh() } }
    var reduceMotion = false { didSet { refresh() } }
    /// What `Viewing` says: the window may be on screen while the Mac sleeps.
    var looking = true { didSet { refresh() } }
    private(set) var running = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        Self.live.add(self)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }

    /// A glow, a light or a spark has nothing to click.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Starts or stops the animations. Called again with the same value, so it must leave an animation already attached alone.
    func setRunning(_ on: Bool) {}

    /// A layer gets no tint from the system: a subclass sets its colours here, and again when the appearance changes.
    func resolveColors() {}

    func refresh() {
        running = ringAnimates(windowVisible: windowVisible, reduceMotion: reduceMotion) && looking
        setRunning(running)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        guard let window else { windowVisible = false; return }
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.windowVisible = window.occlusionState.contains(.visible) }
            },
            center.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.windowVisible = false }
            },
        ]
        windowVisible = window.occlusionState.contains(.visible)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        effectiveAppearance.performAsCurrentDrawingAppearance { resolveColors() }
    }

    /// For the self-test: the loops on screen and how many run.
    @MainActor static var counts: (onScreen: Int, running: Int) {
        let hosts = live.allObjects.filter { $0.window != nil }
        return (hosts.count, hosts.filter(\.running).count)
    }
}

extension CALayer {
    /// Idempotent: an animation already attached is left alone, or it would restart each time the view updates.
    func loop(_ animation: @autoclosure () -> CAAnimation, key: String, _ on: Bool) {
        guard on else { return removeAnimation(forKey: key) }
        guard self.animation(forKey: key) == nil else { return }
        let new = animation()
        new.repeatCount = .infinity
        new.preferredFrameRateRange = LoopHostView.frameRate
        add(new, forKey: key)
    }
}

/// A band of light that goes across what it covers: `span` of the width wide, its middle going from `from` to `to` of the width every `period` seconds. Still, it
/// rests at `from`, outside the view, so a still sweep shows nothing.
final class SweepView: LoopHostView {
    let light = CAGradientLayer()
    private let period: CFTimeInterval, span: CGFloat, from: CGFloat, to: CGFloat
    private var animatedWidth: CGFloat = 0
    var tint: NSColor { didSet { resolveColors() } }

    init(tint: NSColor, period: CFTimeInterval, span: CGFloat, from: CGFloat, to: CGFloat) {
        (self.tint, self.period, self.span, self.from, self.to) = (tint, period, span, from, to)
        super.init(frame: .zero)
        layer?.masksToBounds = true
        light.startPoint = CGPoint(x: 0, y: 0.5)
        light.endPoint = CGPoint(x: 1, y: 0.5)
        light.locations = [0, 0.5, 1]
        layer?.addSublayer(light)
        resolveColors()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func resolveColors() {
        var resolved = tint.cgColor
        effectiveAppearance.performAsCurrentDrawingAppearance { resolved = tint.cgColor }
        light.colors = [resolved.copy(alpha: 0) as Any, resolved, resolved.copy(alpha: 0) as Any]
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        light.bounds = CGRect(x: 0, y: 0, width: bounds.width * span, height: bounds.height)
        light.position = CGPoint(x: bounds.width * from, y: bounds.midY)
        CATransaction.commit()
        // the animation holds absolute positions: a new width needs a new one
        if running, animatedWidth != bounds.width { light.removeAnimation(forKey: "sweep"); setRunning(true) }
    }

    override func setRunning(_ on: Bool) {
        animatedWidth = bounds.width
        let sweep = CABasicAnimation(keyPath: "position.x")
        sweep.fromValue = bounds.width * from
        sweep.toValue = bounds.width * to
        sweep.duration = period
        sweep.timingFunction = CAMediaTimingFunction(name: .linear)
        light.loop(sweep, key: "sweep", on)
    }

    var animating: Bool { light.animation(forKey: "sweep") != nil }
}

/// A light over its content, drawn by `SweepView`: it takes the shape of what it is masked or clipped by.
struct Sweep: NSViewRepresentable {
    let tint: NSColor
    let period: CFTimeInterval
    let span: CGFloat
    let from: CGFloat
    let to: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(Viewing.self) private var viewing: Viewing?

    func makeNSView(context: Context) -> SweepView {
        let view = SweepView(tint: tint, period: period, span: span, from: from, to: to)
        view.reduceMotion = reduceMotion
        view.looking = viewing?.animates ?? true
        return view
    }

    func updateNSView(_ view: SweepView, context: Context) {
        if view.tint != tint { view.tint = tint }
        view.reduceMotion = reduceMotion
        view.looking = viewing?.animates ?? true
    }
}
