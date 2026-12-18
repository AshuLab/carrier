#if os(iOS)
import CarrierCore
import QuartzCore
import SwiftUI
import UIKit

/// The spark of thinking: it turns a little and dims, slowly, as one Core Animation animation (`SparkGlyph`).
public struct Twinkle: View {
    // read here, in a body, so the spark is told again when who looks changes: a UIView update does not track it
    @Environment(Viewing.self) private var viewing: Viewing?

    public init() {}

    public var body: some View {
        SparkGlyph(.sparkles, size: 11, color: UIColor(Color.thought), looking: viewing?.animates ?? true)
            .accessibilityHidden(true)
    }
}

/// A glyph that turns and dims, slowly: a layer with the icon drawn in `color`, run by the render server and still under the rule of the rings. It is `size`
/// points square at the default text size, and follows the person's setting like the glyphs around it.
struct SparkGlyph: UIViewRepresentable {
    let icon: AppIcon
    let size: CGFloat
    let color: UIColor
    let looking: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.pieceTheme) private var theme
    @Environment(\.textScale) private var textScale

    init(_ icon: AppIcon, size: CGFloat, color: UIColor, looking: Bool) { self.icon = icon; self.size = size; self.color = color; self.looking = looking }

    func makeUIView(context: Context) -> SparkView {
        let view = SparkView(size: textScale.size(size))
        update(view)
        return view
    }

    func updateUIView(_ view: SparkView, context: Context) { update(view) }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: SparkView, context: Context) -> CGSize? {
        let side = textScale.size(size)
        return CGSize(width: side, height: side)
    }

    private func update(_ view: SparkView) {
        view.size = textScale.size(size)
        view.reduceMotion = reduceMotion
        view.looking = looking
        // read here, so the glyph is drawn again in the set, weight and appearance the person moves to
        let key = "\(icon.rawValue)/\(theme.iconSet.rawValue)/\(theme.iconWeight)/\(colorScheme)/\(view.size)"
        guard view.glyphKey != key else { return }
        view.glyphKey = key
        // at twice the size, for retina
        let side = 2 * view.size
        let resolved = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light))
        let image = MainActor.assumeIsolated {
            IconImages.image(icon, set: theme.iconSet, weight: theme.iconWeight, bold: false, pointSize: side).tinted(resolved, size: CGSize(width: side, height: side))
        }
        view.setImage(image.cgImage)
    }
}

/// The UIKit side of the spark of thinking (`Twinkle`): a glyph that turns a little and dims, slowly, as Core Animation animations the render server runs, under the
/// rule of the rings. The glyph is an image the caller draws in its colour (`setImage`), since a layer gets no tint from the system.
final class SparkView: LoopHostView {
    private static let period: CFTimeInterval = 2.4
    private static let tilt = 18 * Double.pi / 180
    /// One turn of the spark sampled at this many steps: the tilt is a sine and the dimming a cosine, and a line between samples is smooth to the eye and has no
    /// corner where the loop starts again.
    private static let steps = 16
    private let glyph = CALayer()
    /// What the glyph in the layer was drawn from, so `SparkGlyph` draws it again only when that changes.
    var glyphKey: String?
    var size: CGFloat { didSet { if size != oldValue { setNeedsLayout() } } }

    init(size: CGFloat) {
        self.size = size
        super.init(frame: CGRect(x: 0, y: 0, width: size, height: size))
        glyph.contentsGravity = .resizeAspect
        layer.addSublayer(glyph)
        place()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// The glyph, drawn at twice `size` in the colour it shows in.
    func setImage(_ image: CGImage?) { withoutLayerActions { glyph.contents = image } }

    override func layoutSubviews() {
        super.layoutSubviews()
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
