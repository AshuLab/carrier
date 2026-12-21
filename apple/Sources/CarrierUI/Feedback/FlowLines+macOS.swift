#if os(macOS) // macOS only: the Mac's side of the animation, an `NSView`; the iPhone draws no map
import AppKit
import CarrierCore
import QuartzCore
import SwiftUI

/// A way something travels along: small arrowheads go from its start to its end.
public struct FlowLine {
    let path: CGPath
    let color: Color

    public init(path: CGPath, color: Color) { (self.path, self.color) = (path, color) }
}

/// The motion of a map of who connects to whom: arrowheads that travel along each line, from who connects to who accepts, and rings that leave `pulse` (the machine in the middle).
/// It draws only what moves: the lines themselves are the view's under it, and still (a hidden window, Reduce Motion) this shows nothing. Core Animation layers, so nothing in the app ticks.
public struct FlowLines: View {
    let lines: [FlowLine]
    let pulse: CGRect?
    let pulseColor: Color
    // read here, in a body, so the view is made again when who looks changes: an update of an NSView does not track it
    @Environment(Viewing.self) private var viewing: Viewing?

    public init(lines: [FlowLine], pulse: CGRect? = nil, pulseColor: Color = .accentColor) { (self.lines, self.pulse, self.pulseColor) = (lines, pulse, pulseColor) }

    public var body: some View {
        FlowLayer(lines: lines, pulse: pulse, pulseColor: pulseColor, looking: viewing?.animates ?? true)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct FlowLayer: NSViewRepresentable {
    let lines: [FlowLine]
    let pulse: CGRect?
    let pulseColor: Color
    let looking: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> FlowLinesView {
        let view = FlowLinesView()
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ view: FlowLinesView, context: Context) {
        view.show(lines: lines, pulse: pulse, pulseColor: pulseColor)
        view.reduceMotion = reduceMotion
        view.looking = looking
    }
}

final class FlowLinesView: LoopHostView {
    private static let period: CFTimeInterval = 2.2
    /// Past this many lines each carries one arrowhead and not two.
    private static let crowded = 10
    private var lines: [FlowLine] = []
    private var pulse: CGRect?
    private var pulseColor = Color.accentColor
    private var ships: [(layer: CAShapeLayer, line: FlowLine, place: Int, delay: CFTimeInterval)] = []
    private var ring: CALayer?
    private var drawnHeight: CGFloat = -1

    /// How many times the layers were made, for the test.
    private(set) var builds = 0
    /// How many arrowheads travel now, for the test.
    var travelling: Int { ships.filter { $0.layer.animation(forKey: "travel") != nil }.count }

    func show(lines: [FlowLine], pulse: CGRect?, pulseColor: Color) {
        // by the paths and never by the colours: a colour of the tokens is made anew each time it is read and equals no other, and layers made again on every update make SwiftUI update again, without end
        let same = lines.map(\.path) == self.lines.map(\.path) && pulse == self.pulse
        (self.lines, self.pulse, self.pulseColor) = (lines, pulse, pulseColor)
        guard same else { return rebuild() }
        for (index, ship) in ships.enumerated() { ships[index].line = lines[ship.place] }
        resolveColors()
    }

    override func layout() {
        super.layout()
        if drawnHeight != bounds.height { rebuild() }
    }

    /// The paths come with y going down, as SwiftUI draws; a layer's goes up.
    private var flip: CGAffineTransform { CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: bounds.height) }

    private func rebuild() {
        drawnHeight = bounds.height
        builds += 1
        withoutLayerActions {
            ships.forEach { $0.layer.removeFromSuperlayer() }
            ring?.removeFromSuperlayer()
            ring = nil
            ships = lines.enumerated().flatMap { place, line in
                (lines.count > Self.crowded ? [0] : [0, Self.period / 2]).map { delay in
                    let ship = CAShapeLayer()
                    let shape = CGMutablePath()
                    shape.addLines(between: [CGPoint(x: -5, y: -4), CGPoint(x: 4, y: 0), CGPoint(x: -5, y: 4), CGPoint(x: -2, y: 0)])
                    shape.closeSubpath()
                    ship.path = shape
                    ship.isHidden = true
                    layer?.addSublayer(ship)
                    return (ship, line, place, delay)
                }
            }
            if let pulse {
                let ring = CALayer()
                ring.frame = pulse.applying(flip)
                ring.cornerRadius = Tokens.Radius.panel
                ring.borderWidth = 1.5
                ring.opacity = 0
                layer?.addSublayer(ring)
                self.ring = ring
            }
        }
        resolveColors()
        setRunning(running)
    }

    override func resolveColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            withoutLayerActions {
                for ship in ships {
                    let color = NSColor(ship.line.color).cgColor
                    if ship.layer.fillColor != color { ship.layer.fillColor = color }
                }
                let color = NSColor(pulseColor).cgColor
                if let ring, ring.borderColor != color { ring.borderColor = color }
            }
        }
    }

    override func setRunning(_ on: Bool) {
        for ship in ships {
            withoutLayerActions { ship.layer.isHidden = on == false }
            ship.layer.loop(travel(ship.line, delay: ship.delay), key: "travel", on)
        }
        ring?.loop(spread(), key: "spread", on)
    }

    private func travel(_ line: FlowLine, delay: CFTimeInterval) -> CAAnimation {
        var flip = flip
        let along = CAKeyframeAnimation(keyPath: "position")
        along.path = line.path.copy(using: &flip)
        along.calculationMode = .paced
        along.rotationMode = .rotateAuto
        along.duration = Self.period
        along.timeOffset = delay
        return along
    }

    private func spread() -> CAAnimation {
        let size = CABasicAnimation(keyPath: "transform.scale")
        (size.fromValue, size.toValue) = (1, 1.2)
        let fade = CABasicAnimation(keyPath: "opacity")
        (fade.fromValue, fade.toValue) = (0.6, 0)
        let both = CAAnimationGroup()
        both.animations = [size, fade]
        both.duration = 2.4
        both.timingFunction = CAMediaTimingFunction(name: .easeOut)
        return both
    }
}
#endif
