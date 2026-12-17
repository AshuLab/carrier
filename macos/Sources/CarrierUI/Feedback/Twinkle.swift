import AppKit
import CarrierCore
import QuartzCore
import SwiftUI

/// The spark of thinking: it turns a little and dims, slowly, as one Core Animation animation (`SparkGlyph`).
public struct Twinkle: View {
    public init() {}
    public var body: some View { SparkGlyph(.sparkles, size: 11, color: NSColor(Color.thought)) }
}

/// A glyph that turns a little and dims, slowly: a layer with the icon drawn in `color`, run by the render server and still under the rule of the
/// rings. It is `size` points square.
struct SparkGlyph: NSViewRepresentable {
    let icon: AppIcon
    let size: CGFloat
    let color: NSColor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pieceTheme) private var theme
    @Environment(Viewing.self) private var viewing: Viewing?

    init(_ icon: AppIcon, size: CGFloat, color: NSColor) { self.icon = icon; self.size = size; self.color = color }

    func makeNSView(context: Context) -> SparkView {
        let view = SparkView(size: size)
        update(view)
        return view
    }

    func updateNSView(_ view: SparkView, context: Context) { update(view) }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: SparkView, context: Context) -> CGSize? { CGSize(width: size, height: size) }

    private func update(_ view: SparkView) {
        view.reduceMotion = reduceMotion
        view.looking = viewing?.animates ?? true
        // read here, so the glyph is drawn again in the set and weight the person moves to
        view.setGlyph(icon, color: color, set: theme.iconSet, weight: theme.iconWeight)
    }
}

final class SparkView: LoopHostView {
    private static let period: CFTimeInterval = 2.4
    private static let tilt = 18 * Double.pi / 180
    private let glyph = CALayer()
    private let size: CGFloat
    private var shown: (key: String, icon: AppIcon, color: NSColor, set: IconSet, weight: Double)?

    init(size: CGFloat) {
        self.size = size
        super.init(frame: NSRect(x: 0, y: 0, width: size, height: size))
        glyph.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        glyph.contentsGravity = .resizeAspect
        glyph.position = CGPoint(x: size / 2, y: size / 2)
        layer?.addSublayer(glyph)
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
        glyph.contents = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    override func resolveColors() { draw() }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glyph.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    override func setRunning(_ on: Bool) {
        // sin for the tilt and cos for the dimming, as one turn of the spark: 0, +18, 0, -18, 0 degrees and 1, .75, .5, .75, 1 of opacity
        let turn = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        turn.values = [0, Self.tilt, 0, -Self.tilt, 0]
        let dim = CAKeyframeAnimation(keyPath: "opacity")
        dim.values = [1, 0.75, 0.5, 0.75, 1]
        for animation in [turn, dim] {
            animation.calculationMode = .cubic
            animation.duration = Self.period
        }
        glyph.loop(turn, key: "turn", on)
        glyph.loop(dim, key: "dim", on)
    }

    var animating: Bool { glyph.animation(forKey: "turn") != nil }
}
