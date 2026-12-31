#if os(macOS) // macOS only: the lists of the window's header are the Mac's
import AppKit
import CarrierCore
import QuartzCore
import SwiftUI

/// The dot of a process that runs, and of the Running line: it beats, and with Reduce Motion it stands still. A Core Animation layer and not a SwiftUI
/// `repeatForever`, which draws the whole list again at every frame, covered or not.
public struct PulsingDot: View {
    @Environment(\.pieceTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(Viewing.self) private var viewing: Viewing?

    public init() {}

    public var body: some View {
        DotHost(color: NSColor(theme.accent), reduceMotion: reduceMotion, looking: viewing?.animates ?? true)
            .frame(width: DotView.side, height: DotView.side)
            .accessibilityHidden(true)
    }
}

private struct DotHost: NSViewRepresentable {
    let color: NSColor
    let reduceMotion: Bool
    let looking: Bool

    func makeNSView(context: Context) -> DotView {
        let view = DotView()
        update(view)
        return view
    }

    func updateNSView(_ view: DotView, context: Context) { update(view) }

    private func update(_ view: DotView) {
        view.tint = color
        view.reduceMotion = reduceMotion
        view.looking = looking
    }
}

final class DotView: LoopHostView {
    static let side: CGFloat = 6
    private let dot = CALayer()
    var tint = NSColor.controlAccentColor { didSet { if tint != oldValue { resolveColors() } } }

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: Self.side, height: Self.side))
        dot.frame = bounds
        dot.cornerRadius = Self.side / 2
        layer?.addSublayer(dot)
        resolveColors()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func resolveColors() {
        var resolved = tint.cgColor
        effectiveAppearance.performAsCurrentDrawingAppearance { resolved = tint.cgColor }
        withoutLayerActions { dot.backgroundColor = resolved }
    }

    override func setRunning(_ on: Bool) { dot.loop(Self.beat(), key: "beat", on) }

    private static func beat() -> CAAnimation {
        let beat = CABasicAnimation(keyPath: "opacity")
        beat.fromValue = 1
        beat.toValue = 0.35
        beat.duration = 0.8
        beat.autoreverses = true
        beat.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return beat
    }

    var beating: Bool { dot.animation(forKey: "beat") != nil }
}
#endif
