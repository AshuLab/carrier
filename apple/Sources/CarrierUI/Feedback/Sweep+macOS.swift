#if os(macOS) // macOS only: the Mac's side of the animation, an `NSView` (the iPhone's is the `+iOS` file)
import AppKit
import CarrierCore
import QuartzCore
import SwiftUI

/// A band of light that goes across what it covers, as one Core Animation animation: `span` of the width wide, its middle going from `from` to `to` of the width
/// every `period` seconds. It takes the shape of what it is masked or clipped by. Still (a hidden window, Reduce Motion) it rests at `from`, outside the view,
/// so a still sweep shows nothing.
struct Sweep: View {
    let tint: NSColor
    let period: CFTimeInterval
    let span: CGFloat
    let from: CGFloat
    let to: CGFloat
    // read here, in a body, so the view is made again when who looks changes: an update of an NSView does not track it
    @Environment(Viewing.self) private var viewing: Viewing?

    var body: some View {
        SweepLayer(tint: tint, period: period, span: span, from: from, to: to, looking: viewing?.animates ?? true)
            .accessibilityHidden(true)
    }
}

private struct SweepLayer: NSViewRepresentable {
    let tint: NSColor
    let period: CFTimeInterval
    let span: CGFloat
    let from: CGFloat
    let to: CGFloat
    let looking: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> SweepView {
        let view = SweepView(tint: tint, period: period, span: span, from: from, to: to)
        update(view)
        return view
    }

    func updateNSView(_ view: SweepView, context: Context) { update(view) }

    private func update(_ view: SweepView) {
        view.tint = tint
        view.reduceMotion = reduceMotion
        view.looking = looking
    }
}

final class SweepView: LoopHostView {
    private static let key = "sweep"
    let light = CAGradientLayer()
    private let period: CFTimeInterval, span: CGFloat, from: CGFloat, to: CGFloat
    /// The width the animation in the layer was made for, and when its cycle began: the animation holds absolute positions, so a new width needs a new one
    /// that goes on from the same point of the cycle.
    private var animatedWidth: CGFloat = 0
    private var origin: CFTimeInterval?
    var tint: NSColor { didSet { if tint != oldValue { resolveColors() } } }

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
        withoutLayerActions { light.colors = [resolved.copy(alpha: 0) as Any, resolved, resolved.copy(alpha: 0) as Any] }
    }

    override func layout() {
        super.layout()
        withoutLayerActions {
            light.bounds = CGRect(x: 0, y: 0, width: bounds.width * span, height: bounds.height)
            light.position = CGPoint(x: bounds.width * from, y: bounds.midY)
        }
        if running, bounds.width > 0, animatedWidth != bounds.width {
            light.removeAnimation(forKey: Self.key)
            start()
        }
    }

    override func setRunning(_ on: Bool) {
        guard on else {
            origin = nil
            return light.removeAnimation(forKey: Self.key)
        }
        // with no width there is nothing to cross: layout() starts it when the view has one
        if bounds.width > 0, light.animation(forKey: Self.key) == nil { start() }
    }

    private func start() {
        let now = CACurrentMediaTime()
        let origin = origin ?? now
        self.origin = origin
        animatedWidth = bounds.width
        let sweep = CABasicAnimation(keyPath: "position.x")
        sweep.fromValue = bounds.width * from
        sweep.toValue = bounds.width * to
        sweep.duration = period
        sweep.timingFunction = CAMediaTimingFunction(name: .linear)
        // a light that was halfway across stays halfway across when the width changes
        sweep.timeOffset = (now - origin).truncatingRemainder(dividingBy: period)
        light.loop(sweep, key: Self.key, true)
    }

    var animating: Bool { light.animation(forKey: Self.key) != nil }
}
#endif
