#if os(macOS) // macOS only: the Mac's side of the animation, an `NSView` (the iPhone's is the `+iOS` file)
import AppKit
import CarrierCore
import QuartzCore
import SwiftUI

/// The spark of thinking: it turns a little and dims, slowly, as one Core Animation animation (`SparkGlyph`).
public struct Twinkle: View {
    // read here, in a body, so the spark is told again when who looks changes: an update of an NSView does not track it
    @Environment(Viewing.self) private var viewing: Viewing?

    public init() {}

    public var body: some View {
        SparkGlyph(.sparkles, size: 11, color: NSColor(Color.thought), looking: viewing?.animates ?? true)
            .accessibilityHidden(true)
    }
}

/// A glyph that turns a little and dims, slowly: a layer with the icon drawn in `color`, run by the render server and still under the rule of the
/// rings. It is `size` points square at the default text size, and follows the person's setting like the glyphs around it.
struct SparkGlyph: NSViewRepresentable {
    let icon: AppIcon
    let size: CGFloat
    let color: NSColor
    let looking: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pieceTheme) private var theme
    @Environment(\.textScale) private var textScale

    init(_ icon: AppIcon, size: CGFloat, color: NSColor, looking: Bool) { self.icon = icon; self.size = size; self.color = color; self.looking = looking }

    func makeNSView(context: Context) -> SparkView {
        let view = SparkView(size: textScale.size(size))
        update(view)
        return view
    }

    func updateNSView(_ view: SparkView, context: Context) { update(view) }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: SparkView, context: Context) -> CGSize? {
        let side = textScale.size(size)
        return CGSize(width: side, height: side)
    }

    private func update(_ view: SparkView) {
        view.size = textScale.size(size)
        view.reduceMotion = reduceMotion
        view.looking = looking
        // read here, so the glyph is drawn again in the set and weight the person moves to
        view.setGlyph(icon, color: color, set: theme.iconSet, weight: theme.iconWeight)
    }
}

final class SparkView: LoopHostView {
    private static let period: CFTimeInterval = 2.4
    private static let tilt = 18 * Double.pi / 180
    /// One turn of the spark sampled at this many steps: the tilt is a sine and the dimming a cosine, and a line between samples is smooth to the eye and has no
    /// corner where the loop starts again.
    private static let steps = 16
    private let glyph = CALayer()
    var size: CGFloat { didSet { if size != oldValue { needsLayout = true; draw() } } }
    private var shown: (key: String, icon: AppIcon, color: NSColor, set: IconSet, weight: Double)?

    init(size: CGFloat) {
        self.size = size
        super.init(frame: NSRect(x: 0, y: 0, width: size, height: size))
        glyph.contentsGravity = .resizeAspect
        layer?.addSublayer(glyph)
        place()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Draws the glyph again when what it is drawn from changed since it was last drawn.
    func setGlyph(_ icon: AppIcon, color: NSColor, set: IconSet, weight: Double) {
        let key = "\(icon.rawValue)/\(set.rawValue)/\(weight)/\(color)"
        guard shown?.key != key else { return }
        shown = (key, icon, color, set, weight)
        draw()
    }

    /// At twice the size, for retina; a layer gets no tint from the system.
    private func draw() {
        guard let shown else { return }
        var resolved = shown.color
        effectiveAppearance.performAsCurrentDrawingAppearance { resolved = shown.color.usingColorSpace(.sRGB) ?? shown.color }
        let side = 2 * size
        let image = MainActor.assumeIsolated {
            IconImages.image(shown.icon, set: shown.set, weight: shown.weight, bold: false, pointSize: side).tinted(resolved, size: NSSize(width: side, height: side))
        }
        withoutLayerActions { glyph.contents = image.cgImage(forProposedRect: nil, context: nil, hints: nil) }
    }

    override func resolveColors() { draw() }

    override func layout() {
        super.layout()
        place()
    }

    private func place() {
        withoutLayerActions {
            glyph.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            glyph.position = CGPoint(x: bounds.midX, y: bounds.midY)
        }
    }

    override func setRunning(_ on: Bool) {
        glyph.loop(Self.curve("transform.rotation.z") { sin($0) * Self.tilt }, key: "turn", on)
        glyph.loop(Self.curve("opacity") { 0.75 + 0.25 * cos($0) }, key: "dim", on)
    }

    /// `value` of the angle of one turn, from 0 to 2π: 0, +18, 0, -18, 0 degrees of tilt and 1, .75, .5, .75, 1 of opacity.
    private static func curve(_ keyPath: String, _ value: (Double) -> Double) -> CAAnimation {
        let curve = CAKeyframeAnimation(keyPath: keyPath)
        curve.values = (0...steps).map { value(2 * .pi * Double($0) / Double(steps)) }
        curve.duration = period
        return curve
    }

    var animating: Bool { glyph.animation(forKey: "turn") != nil }
}
#endif
