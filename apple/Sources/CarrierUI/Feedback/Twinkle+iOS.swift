#if os(iOS)
import CarrierCore
import QuartzCore
import UIKit

/// The UIKit side of the spark of thinking (`Twinkle`): a glyph that turns a little and dims, slowly, as Core Animation animations the render server runs, under the
/// rule of the rings. The glyph is an image the caller draws in its colour (`setImage`), since a layer gets no tint from the system.
/// shortcut: `Twinkle` and its `SparkGlyph` (which draw the image from the icons) stay macOS-only until the icons are on the iPhone; then they ask `setImage` for the glyph.
final class SparkView: LoopHostView {
    private static let period: CFTimeInterval = 2.4
    private static let tilt = 18 * Double.pi / 180
    /// One turn of the spark sampled at this many steps: the tilt is a sine and the dimming a cosine, and a line between samples is smooth to the eye and has no
    /// corner where the loop starts again.
    private static let steps = 16
    private let glyph = CALayer()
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
