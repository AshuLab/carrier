#if os(macOS) // macOS only: the Mac's side of the animation, an `NSView` (the iPhone's is the `+iOS` file)
import AppKit
import CarrierCore
import QuartzCore

/// The AppKit side of a motion that loops: its layers are made once and the render server runs the animation, so nothing in the app ticks it. A SwiftUI
/// `TimelineView` evaluates its body every frame and walks the attribute graph each time; this does neither. It runs by the rule of the rings: the window
/// can be seen (and `Viewing` says someone looks) and Reduce Motion is off. Otherwise the layers show their still state.
class LoopHostView: NSView {
    private static let live = NSHashTable<LoopHostView>.weakObjects()
    /// The same cap as the rings': uncapped, the render server recomposes at the display's rate.
    fileprivate static let frameRate = CAFrameRateRange(minimum: 20, maximum: 20, preferred: 20)
    private var watch: WindowVisibility?

    // Each one acts only on a change: SwiftUI sets them again on every update of the view that holds this one.
    var windowVisible = false { didSet { if windowVisible != oldValue { refresh() } } }
    var reduceMotion = false { didSet { if reduceMotion != oldValue { refresh() } } }
    /// What `Viewing` says: the window may be on screen while the Mac sleeps.
    var looking = true { didSet { if looking != oldValue { refresh() } } }
    private(set) var running = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        Self.live.add(self)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// A glow, a light or a spark has nothing to click.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Starts or stops the animations. Called again with the same value, so it must leave an animation already attached alone.
    func setRunning(_ on: Bool) {}

    /// A layer gets no tint from the system: a subclass sets its colours here, and again when the appearance changes.
    func resolveColors() {}

    func refresh() {
        running = ringAnimates(windowVisible: windowVisible, reduceMotion: reduceMotion) && looking
        setRunning(running)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        watch = window.map { window in WindowVisibility(window) { [weak self] in self?.windowVisible = $0 } }
        if window == nil { windowVisible = false }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        effectiveAppearance.performAsCurrentDrawingAppearance { resolveColors() }
    }

    /// For the self-test: the loops on screen and how many run.
    @MainActor static var counts: (onScreen: Int, running: Int) {
        let hosts = live.allObjects.filter { $0.window != nil }
        return (hosts.count, hosts.filter(\.running).count)
    }
}

/// A change to a layer that shows at once: a layer animates what it is set to by default, and a layout or a colour is not a motion.
func withoutLayerActions(_ body: () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    body()
    CATransaction.commit()
}

extension CALayer {
    /// Idempotent: an animation already attached is left alone, or it would restart each time the view updates. It is only made when it is attached.
    func loop(_ animation: @autoclosure () -> CAAnimation, key: String, _ on: Bool) {
        guard on else { return removeAnimation(forKey: key) }
        guard self.animation(forKey: key) == nil else { return }
        let new = animation()
        new.repeatCount = .infinity
        new.preferredFrameRateRange = LoopHostView.frameRate
        add(new, forKey: key)
    }
}
#endif
