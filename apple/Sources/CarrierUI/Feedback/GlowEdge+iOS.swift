#if os(iOS)
import CarrierCore
import QuartzCore
import SwiftUI
import UIKit

/// The glow on the card's edge. Working, a bright arc goes round once every few seconds. Waiting for the person, it does not go anywhere: the
/// whole edge is lit and breathes, as a light that waits. Without `moves` it is still: the arc, or the edge half lit.
/// Both motions are Core Animation, run by the render server (`GlowEdgeView`) at 20 frames a second at most: the SwiftUI version evaluated the view and painted the
/// conic gradient on the CPU thirty times a second for as long as an agent worked.
public struct GlowEdge: View {
    let color: Color
    let waiting: Bool
    let moves: Bool
    /// The card's corners; the update pill passes half its height, a capsule.
    var cornerRadius: CGFloat = Tokens.Radius.card

    public init(
        color: Color,
        waiting: Bool,
        moves: Bool,
        cornerRadius: CGFloat = Tokens.Radius.card
    ) {
        self.color = color
        self.waiting = waiting
        self.moves = moves
        self.cornerRadius = cornerRadius
    }

    // read here, in a body, so the glow is told again when who looks changes: an update of a UIView does not track it
    @Environment(Viewing.self) private var viewing: Viewing?

    public var body: some View {
        GlowEdgeHost(color: UIColor(color), waiting: waiting, moves: moves, cornerRadius: cornerRadius, looking: viewing?.animates ?? true)
            .accessibilityHidden(true)
    }
}

private struct GlowEdgeHost: UIViewRepresentable {
    let color: UIColor
    let waiting: Bool
    let moves: Bool
    let cornerRadius: CGFloat
    let looking: Bool

    func makeUIView(context: Context) -> GlowEdgeView {
        let view = GlowEdgeView()
        update(view)
        return view
    }

    func updateUIView(_ view: GlowEdgeView, context: Context) { update(view) }

    private func update(_ view: GlowEdgeView) {
        view.tint = color
        view.cornerRadius = cornerRadius
        view.waiting = waiting
        // `moves` is the caller's say, Reduce Motion included: a caller may let it move with Reduce Motion on
        view.reduceMotion = moves == false
        view.looking = looking
    }
}

/// The card's edge as layers. Working: a conic gradient (the arc, clear over most of its turn) turns inside a mask that is the edge's stroke, so it
/// shows only on the edge. Waiting: the stroke itself is lit and its opacity breathes.
final class GlowEdgeView: LoopHostView {
    private static let lineWidth: CGFloat = 1.2
    /// The arc's tail, head and fade, over a clear rest of the circle.
    private static let stops: [(alpha: CGFloat, at: NSNumber)] = [(0, 0), (0, 0.62), (0.95, 0.82), (0.4, 0.92), (0, 1)]
    private static let period: CFTimeInterval = 3.4
    private static let breath: CFTimeInterval = 0.9
    /// A conic gradient of Core Animation starts 45° from where its end point says (measured on screen against the SwiftUI arc this replaced: the two images
    /// differ by 23 over 385 when it is added).
    private static let conicStart = CGFloat.pi / 4
    /// What shows while the arc does not turn (a little past its start, 200° round), and how lit the waiting edge is while it does not breathe.
    private static let stillArc = conicStart - .pi * 200 / 180
    private static let stillLevel: Float = 0.71

    private let arc = CALayer()
    private let gradient = CAGradientLayer()
    private let arcMask = CAShapeLayer()
    private let border = CAShapeLayer()

    var tint = UIColor.white { didSet { if tint != oldValue { resolveColors() } } }
    var cornerRadius: CGFloat = Tokens.Radius.card { didSet { if cornerRadius != oldValue { setNeedsLayout() } } }
    var waiting = false { didSet { if waiting != oldValue { show() } } }

    init() {
        super.init(frame: .zero)
        arcMask.fillColor = nil
        arcMask.strokeColor = UIColor.white.cgColor
        arcMask.lineWidth = Self.lineWidth
        arc.mask = arcMask
        // a square bigger than the card, so the corners of the gradient never turn into view
        gradient.type = .conic
        gradient.startPoint = CGPoint(x: 0.5, y: 0.5)
        gradient.endPoint = CGPoint(x: 0.5, y: 1)
        gradient.locations = Self.stops.map(\.at)
        gradient.transform = CATransform3DMakeRotation(Self.stillArc, 0, 0, 1)
        // the layers of a UIView are y-down and a conic gradient turns the other way round in them: flipped, the arc is the Mac's, with the Mac's numbers
        arc.sublayerTransform = CATransform3DMakeScale(1, -1, 1)
        arc.addSublayer(gradient)
        border.fillColor = nil
        border.lineWidth = Self.lineWidth
        border.shadowOffset = .zero
        border.shadowRadius = 6
        border.shadowOpacity = 0.35
        border.opacity = Self.stillLevel
        layer.addSublayer(arc)
        layer.addSublayer(border)
        show()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func show() {
        arc.isHidden = waiting
        border.isHidden = waiting == false
        resolveColors()
        setRunning(running)
    }

    override func resolveColors() {
        let resolved = tint.resolvedColor(with: traitCollection).cgColor
        withoutLayerActions {
            gradient.colors = Self.stops.map { resolved.copy(alpha: $0.alpha) as Any }
            border.strokeColor = resolved.copy(alpha: 0.9)
            border.shadowColor = resolved
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // a frame of nothing has no edge: insetting it would hand a null rectangle to the path
        guard bounds.width > Self.lineWidth, bounds.height > Self.lineWidth else { return }
        withoutLayerActions {
            let half = Self.lineWidth / 2
            let radius = max(min(cornerRadius, min(bounds.width, bounds.height) / 2) - half, 0)
            let path = CGPath(roundedRect: bounds.insetBy(dx: half, dy: half), cornerWidth: radius, cornerHeight: radius, transform: nil)
            for stroke in [arcMask, border] {
                stroke.frame = bounds
                stroke.path = path
            }
            arc.frame = bounds
            let reach = hypot(bounds.width, bounds.height)
            gradient.bounds = CGRect(x: 0, y: 0, width: reach, height: reach)
            gradient.position = CGPoint(x: bounds.midX, y: bounds.midY)
        }
    }

    override func setRunning(_ on: Bool) {
        gradient.loop(Self.turn(), key: "turn", on && waiting == false)
        border.loop(Self.breathe(), key: "breathe", on && waiting)
    }

    private static func turn() -> CAAnimation {
        let turn = CABasicAnimation(keyPath: "transform.rotation.z")
        turn.fromValue = conicStart
        turn.toValue = conicStart - 2 * .pi
        turn.duration = period
        turn.timingFunction = CAMediaTimingFunction(name: .linear)
        return turn
    }

    private static func breathe() -> CAAnimation {
        let breathe = CABasicAnimation(keyPath: "opacity")
        breathe.fromValue = 0.28
        breathe.toValue = 1
        breathe.duration = breath
        breathe.autoreverses = true
        breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return breathe
    }

    /// For the tests: which of the two motions is attached.
    var turning: Bool { gradient.animation(forKey: "turn") != nil }
    var breathing: Bool { border.animation(forKey: "breathe") != nil }
}
#endif
