#if os(iOS)
import CarrierCore
import QuartzCore
import SwiftUI
import UIKit

/// A ring: a faint track and an arc over it. The arc turns with one Core Animation animation, capped at 20 fps, which the
/// render server runs: nothing in the app ticks it, where a SwiftUI repeating animation costs 9% to 12% of a core.
public final class RingLayer: CALayer {
    public static let spinKey = "spin"

    let track = CAShapeLayer(), arc = CAShapeLayer()

    /// A ring of `diameter` points; the arc turns only when `animate` is true.
    public static func make(diameter: CGFloat, lineWidth: CGFloat, color: CGColor, animate: Bool) -> RingLayer {
        let ring = RingLayer()
        ring.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        let path = CGPath(ellipseIn: ring.bounds.insetBy(dx: lineWidth / 2, dy: lineWidth / 2), transform: nil)
        for layer in [ring.track, ring.arc] {
            layer.frame = ring.bounds
            layer.path = path
            layer.fillColor = nil
            layer.lineWidth = lineWidth
            ring.addSublayer(layer)
        }
        ring.arc.strokeEnd = 0.25
        ring.arc.lineCap = .round
        ring.setColor(color)
        ring.setAnimating(animate)
        return ring
    }

    public func setColor(_ color: CGColor) {
        track.strokeColor = color.copy(alpha: 0.25)
        arc.strokeColor = color
    }

    public func setAnimating(_ on: Bool) { arc.setSpinning(on) }
}

fileprivate extension CALayer {
    /// Idempotent: an animation already attached is left alone, or it would restart every time the view updates.
    func setSpinning(_ on: Bool) {
        guard on else { return removeAnimation(forKey: RingLayer.spinKey) }
        guard animation(forKey: RingLayer.spinKey) == nil else { return }
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        // the layers of a UIView are y-down, so a positive turn is the clockwise one the Mac's negative turn is
        spin.toValue = 2 * Double.pi
        spin.duration = 1
        spin.repeatCount = .infinity
        spin.timingFunction = CAMediaTimingFunction(name: .linear)
        // uncapped, the render server recomposes at the display rate (see IconController.bounce)
        spin.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 20, preferred: 20)
        add(spin, forKey: RingLayer.spinKey)
    }
}

/// Hosts a RingLayer and decides whether it turns from the window's visibility and Reduce Motion. A window that leaves the screen, or an app that goes to the
/// background, does not stop animations, so the host watches the window and its scene itself (`SceneVisibility`).
public final class RingHostView: UIView {
    private static let live = NSHashTable<RingHostView>.weakObjects()

    /// The layer that turns and the one that is centred: the ring's arc inside its ring, or the glyph itself.
    private let spinner: CALayer, root: CALayer
    private let ring: RingLayer?
    private let tint: UIColor
    private var watch: SceneVisibility?

    var windowVisible = false { didSet { refresh() } }
    var reduceMotion = false { didSet { refresh() } }

    public init(diameter: CGFloat, lineWidth: CGFloat, color: UIColor) {
        let ring = RingLayer.make(diameter: diameter, lineWidth: lineWidth, color: color.cgColor, animate: false)
        self.ring = ring
        (root, spinner, tint) = (ring, ring.arc, color)
        super.init(frame: CGRect(x: 0, y: 0, width: diameter, height: diameter))
        setUp(diameter)
    }

    /// A white icon, `diameter` points square.
    public init(symbol: AppIcon, diameter: CGFloat) {
        let glyph = CALayer()
        glyph.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        glyph.contents = Self.whiteImage(symbol, diameter: diameter, set: IconSet.defaultSet, weight: IconWeight.defaultWeight)
        glyph.contentsGravity = .resizeAspect
        (ring, root, spinner, tint) = (nil, glyph, glyph, .white)
        super.init(frame: CGRect(x: 0, y: 0, width: diameter, height: diameter))
        setUp(diameter)
    }

    /// White because a layer gets no tint from the system, and at twice the size for retina.
    private static func whiteImage(_ icon: AppIcon, diameter: CGFloat, set: IconSet, weight: Double) -> CGImage? {
        MainActor.assumeIsolated {
            IconImages.image(icon, set: set, weight: weight, bold: true, pointSize: 2 * diameter)
                .tinted(.white, size: CGSize(width: 2 * diameter, height: 2 * diameter)).cgImage
        }
    }

    private var glyphShown: String?

    /// Draws the glyph again when the set or the weight changed since it was last drawn.
    func setGlyph(_ icon: AppIcon, diameter: CGFloat, set: IconSet, weight: Double) {
        let key = "\(icon.rawValue)/\(set.rawValue)/\(weight)"
        guard ring == nil, glyphShown != key else { return }
        glyphShown = key
        root.contents = Self.whiteImage(icon, diameter: diameter, set: set, weight: weight)
    }

    private func setUp(_ diameter: CGFloat) {
        isUserInteractionEnabled = false
        layer.addSublayer(root)
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: RingHostView, _) in view.resolveColors() }
        // centred from the start: layout() only runs when the view is resized
        root.position = CGPoint(x: diameter / 2, y: diameter / 2)
        Self.live.add(self)
    }

    public required init?(coder: NSCoder) { fatalError("not used") }

    public override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        watch = window.map { window in SceneVisibility(window) { [weak self] in self?.windowVisible = $0 } }
        if window == nil { windowVisible = false }
    }

    private func resolveColors() {
        // a layer gets no tint from the system, so its colour is resolved again when the appearance changes
        ring?.setColor(tint.resolvedColor(with: traitCollection).cgColor)
    }

    var animating: Bool { spinner.animation(forKey: RingLayer.spinKey) != nil }

    private func refresh() {
        spinner.setSpinning(ringAnimates(windowVisible: windowVisible, reduceMotion: reduceMotion))
    }

    /// For the self-test: the rings on screen (the looping layers of `LoopHostView` with them) and how many turn.
    @MainActor public static var summary: String {
        let rings = live.allObjects.filter { $0.window != nil }
        let loops = LoopHostView.counts
        return "rings=\(rings.count + loops.onScreen) animating=\(rings.filter(\.animating).count + loops.running)"
    }
}

public struct SpinningRing: UIViewRepresentable {
    var diameter: CGFloat = 16
    var lineWidth: CGFloat = 2.5
    var color: UIColor = .systemGreen

    public init(
        diameter: CGFloat = 16,
        lineWidth: CGFloat = 2.5,
        color: UIColor = .systemGreen
    ) {
        self.diameter = diameter
        self.lineWidth = lineWidth
        self.color = color
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public func makeUIView(context: Context) -> RingHostView {
        let view = RingHostView(diameter: diameter, lineWidth: lineWidth, color: color)
        view.reduceMotion = reduceMotion
        return view
    }

    public func updateUIView(_ view: RingHostView, context: Context) { view.reduceMotion = reduceMotion }

    public func sizeThatFits(_ proposal: ProposedViewSize, uiView: RingHostView, context: Context) -> CGSize? {
        CGSize(width: diameter, height: diameter)
    }
}

/// A glyph that turns by the ring's rule: the same animation, and the same window-visibility and Reduce Motion gating.
public struct SpinningGlyph: UIViewRepresentable {
    var symbol: AppIcon
    var diameter: CGFloat

    public init(symbol: AppIcon, diameter: CGFloat) { self.symbol = symbol; self.diameter = diameter }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pieceTheme) private var theme

    public func makeUIView(context: Context) -> RingHostView {
        let view = RingHostView(symbol: symbol, diameter: diameter)
        view.reduceMotion = reduceMotion
        return view
    }

    public func updateUIView(_ view: RingHostView, context: Context) {
        view.reduceMotion = reduceMotion
        // read here, so the glyph is drawn again in the set and weight the person moves to
        view.setGlyph(symbol, diameter: diameter, set: theme.iconSet, weight: theme.iconWeight)
    }

    public func sizeThatFits(_ proposal: ProposedViewSize, uiView: RingHostView, context: Context) -> CGSize? {
        CGSize(width: diameter, height: diameter)
    }
}
#endif
