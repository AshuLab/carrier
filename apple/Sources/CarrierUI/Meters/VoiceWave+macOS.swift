#if os(macOS) // macOS only: layers in an `NSView`
import AppKit
import CarrierCore
import SwiftUI

/// A voice opening to both sides of the middle: bars that stay in their place, each with its own band of the voice, the low by the middle and the high at the ends. The voice of an agent is drawn in the accent and the person's in the text's color.
public struct VoiceWave<Middle: View>: View {
    let waits: Bool
    let dimmed: Bool
    let sound: (Date) -> VoiceSound
    let middle: Middle
    @State private var gap: CGFloat = 0
    @Environment(\.pieceTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(Viewing.self) private var viewing: Viewing?

    /// `waits`: the person waits for something, and the bars breathe. `sound` is asked for the voice at a moment a little ahead.
    public init(waits: Bool = false, dimmed: Bool = false, sound: @escaping (Date) -> VoiceSound, @ViewBuilder middle: () -> Middle) {
        (self.waits, self.dimmed, self.sound, self.middle) = (waits, dimmed, sound, middle())
    }

    public var body: some View {
        middle.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { gap = $0 }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(VoiceWaveBars(waits: waits, dimmed: dimmed, sound: sound, gap: gap, accent: theme.accent, reduceMotion: reduceMotion, looking: viewing?.animates != false))
    }
}

private struct VoiceWaveBars: NSViewRepresentable {
    let waits: Bool
    let dimmed: Bool
    let sound: (Date) -> VoiceSound
    let gap: CGFloat
    let accent: Color
    let reduceMotion: Bool
    let looking: Bool

    func makeNSView(context: Context) -> VoiceWaveView { VoiceWaveView() }

    func updateNSView(_ view: VoiceWaveView, context: Context) {
        view.sound = sound
        view.accent = NSColor(accent)
        view.gap = gap
        view.waits = waits
        view.dimmed = dimmed
        view.reduceMotion = reduceMotion
        view.looking = looking
    }

    static func dismantleNSView(_ view: VoiceWaveView, coordinator: ()) { view.setRunning(false) }
}

/// The app says how tall each bar is twenty times a second, and the render server takes it there at the display's pace: the GPU makes every frame between two of them. In silence nothing is sent and the voice is asked for less often; while nobody can see the window nothing runs.
final class VoiceWaveView: LoopHostView {
    static let (step, thick): (CGFloat, CGFloat) = (5, 3)
    static let (tick, idle) = (1 / 20.0, 1 / 8.0)
    private static let frames = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)

    var sound: (Date) -> VoiceSound = { _ in VoiceSound() }
    var accent = NSColor.controlAccentColor { didSet { if accent != oldValue { resolveColors() } } }
    var gap: CGFloat = 0 { didSet { if gap != oldValue { needsLayout = true } } }
    var waits = false { didSet { if waits != oldValue { breathe() } } }
    var dimmed = false { didSet { if dimmed != oldValue { layer?.opacity = dimmed ? 0.5 : 1 } } }

    /// The bars at the right of the middle, from it out. The ones at the left are the same layers: the replicator draws their mirror.
    private(set) var bars: [CALayer] = []
    private let mirror = CAReplicatorLayer()
    private var levels = VoiceTrack.silence
    private var agent = false
    private var still = true
    private var timer: Timer?
    private(set) var interval: Double?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        (mirror.instanceCount, mirror.instanceTransform) = (2, CATransform3DMakeScale(-1, 1, 1))
        layer?.addSublayer(mirror)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layout() {
        super.layout()
        let count = max(0, Int(((bounds.width - gap) / 2 - 6 + Self.step - Self.thick) / Self.step))
        withoutLayerActions {
            mirror.frame = bounds
            if count != bars.count {
                bars.forEach { $0.removeFromSuperlayer() }
                bars = (0..<count).map { index in
                    let bar = CALayer()
                    bar.cornerRadius = Self.thick / 2
                    bar.bounds = CGRect(x: 0, y: 0, width: Self.thick, height: Self.thick)
                    bar.opacity = Self.rest(index, of: count)
                    mirror.addSublayer(bar)
                    return bar
                }
            }
            for (index, bar) in bars.enumerated() { bar.position = CGPoint(x: bounds.midX + gap / 2 + 6 + Self.thick / 2 + CGFloat(index) * Self.step, y: bounds.midY) }
        }
        effectiveAppearance.performAsCurrentDrawingAppearance { resolveColors() }
        breathe()
    }

    private static func rest(_ index: Int, of count: Int) -> Float { 0.35 * (1 - 0.5 * Float(index) / Float(max(count - 1, 1))) }

    override func resolveColors() {
        let color = (agent || waits ? accent : .labelColor).cgColor
        bars.forEach { $0.backgroundColor = color }
    }

    override func setRunning(_ on: Bool) {
        pace(on ? still ? Self.idle : Self.tick : nil)
        if on == false { settle() }
        breathe()
    }

    private func pace(_ new: Double?) {
        guard new != interval else { return }
        timer?.invalidate()
        (timer, interval) = (nil, new)
        guard let new else { return }
        let timer = Timer(timeInterval: new, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.follow() } }
        timer.tolerance = new / 10
        // it goes on while a menu is open or the window scrolls
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// One step: each band goes up at once and lets go slowly, as the ear does.
    func follow() {
        let now = sound(Date().addingTimeInterval(Self.tick))
        let loud = now.bands.contains { $0 > 0.05 }
        if loud, now.agent != agent { agent = now.agent; effectiveAppearance.performAsCurrentDrawingAppearance { resolveColors() } }
        for (index, band) in now.bands.enumerated() { levels[index] = band > levels[index] ? band : max(band, levels[index] * 0.62) }
        let quiet = levels.allSatisfy { $0 < 0.05 }
        if quiet, still { return }
        still = quiet
        draw()
        pace(quiet ? Self.idle : Self.tick)
        breathe()
    }

    private func draw() {
        let loudest = levels.max() ?? 0
        withoutLayerActions {
            for (index, bar) in bars.enumerated() {
                let far = Float(index) / Float(max(bars.count - 1, 1))
                let place = far * Float(levels.count - 1)
                let (low, part) = (Int(place), place - place.rounded(.down))
                let band = levels[low] * (1 - part) + levels[min(low + 1, levels.count - 1)] * part
                // part of the whole voice in every bar, so it opens as one, and the rest its own band, so no two go together
                let tall = pow(0.35 * loudest + 0.65 * band, 1.4) * (1 - 0.35 * far)
                let height = Self.thick + CGFloat(tall) * (bounds.height - Self.thick)
                let rest = Self.rest(index, of: bars.count)
                move(bar, to: still ? Self.thick : height, opacity: still ? rest : rest + (1 - 0.35 * far - rest) * min(1, Float(height - Self.thick) / 6), over: still ? 0.2 : Self.tick)
            }
        }
    }

    private func move(_ bar: CALayer, to height: CGFloat, opacity: Float, over time: Double) {
        let before = bar.bounds.height
        guard abs(height - before) > 0.4 || abs(opacity - bar.opacity) > 0.04 else { return }
        let (tall, strong) = (CABasicAnimation(keyPath: "bounds.size.height"), CABasicAnimation(keyPath: "opacity"))
        (tall.fromValue, strong.fromValue) = (before, bar.opacity)
        for change in abs(opacity - bar.opacity) > 0.04 ? [tall, strong] : [tall] {
            change.duration = time
            change.preferredFrameRateRange = Self.frames
            bar.add(change, forKey: change.keyPath)
        }
        bar.bounds.size.height = height
        bar.opacity = opacity
    }

    private func settle() {
        (levels, still) = (VoiceTrack.silence, true)
        withoutLayerActions {
            for (index, bar) in bars.enumerated() {
                bar.removeAllAnimations()
                bar.bounds.size.height = Self.thick
                bar.opacity = Self.rest(index, of: bars.count)
            }
        }
    }

    /// While the person waits, in silence: a loop the render server runs by itself, with nothing asked of the app.
    private func breathe() {
        let on = running && waits && still
        if on { effectiveAppearance.performAsCurrentDrawingAppearance { resolveColors() } }
        for (index, bar) in bars.enumerated() {
            let far = CGFloat(index) / CGFloat(max(bars.count - 1, 1))
            bar.loop({
                let breath = CABasicAnimation(keyPath: "bounds.size.height")
                breath.toValue = Self.thick + (bounds.height - Self.thick) * 0.4 * (1 - far)
                (breath.duration, breath.autoreverses, breath.timingFunction) = (0.8, true, CAMediaTimingFunction(name: .easeInEaseOut))
                return breath
            }(), key: "breath", on)
        }
    }
}
#endif
