import AppKit
import CarrierCore
import CarrierUI
import QuartzCore

/// Holds the icon's layers. It takes no clicks: the button underneath has to receive them to open the menu.
final class PassthroughView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Draws the status item with Core Animation layers on its button, never a swapped image: swapping costs CPU and resets an
/// open menu. The logo, the count, the call's pill, the cup and the orange dot, and while epics run the two stripes of the logo's
/// trail blinking: Core Animation animations on their layers, capped at 20 fps, so the app has no timer and draws nothing per frame. Main thread only.
final class IconController {
    /// Where the app reaches the icon from: the status item lives as long as the app does.
    static var shared: IconController?

    static func install(on item: NSStatusItem) {
        shared = IconController(item: item)
    }

    private let item: NSStatusItem
    let host = PassthroughView()
    private let text = CATextLayer(), badge = CALayer(), cup = CALayer(), pill = CALayer(), phone = CALayer(), callTime = CATextLayer()
    /// The body of the logo and the two stripes of its trail: plain color, each cut by its part of the drawing.
    private let logo = [CALayer(), CALayer(), CALayer()]
    private var state = IconState()
    private let store = AppPreferences()
    private var defaultsWatch: NSObjectProtocol?, motionWatch: NSObjectProtocol?
    /// What is moving now; an animation is only attached when this changes, or it would restart every second.
    private var trailMoves = false, phoneMoves = false
    private var appearanceWatch: NSKeyValueObservation?

    private static let logoSize = CGSize(width: 23, height: 11.2)
    private let font = NSFont.statusItemDigits

    private init(item: NSStatusItem) {
        self.item = item
        host.wantsLayer = true
        badge.cornerRadius = 3
        for symbol in [phone, cup] { symbol.contentsGravity = .resizeAspect }
        for (layer, part) in zip(logo, Self.logoParts()) {
            let mask = CALayer()
            mask.frame = CGRect(origin: .zero, size: Self.logoSize)
            mask.contents = part
            layer.mask = mask
        }
        pill.cornerRadius = 9
        pill.borderWidth = 0.5
        for layer in logo + [text, pill, phone, callTime, cup, badge] { host.layer?.addSublayer(layer) }
        item.button?.addSubview(host)
        // a layer gets no tint from the system, so its colours are resolved again whenever the button's appearance changes
        appearanceWatch = item.button?.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async { self?.draw() }
        }
        // the General page writes user defaults: the icon follows without a relaunch
        defaultsWatch = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.reloadSettings()
        }
        motionWatch = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.reloadSettings()
        }
        state.animates = animates
        draw()
    }

    func show(_ connection: ConnectionState) {
        let (awake, sessionsWaiting, call) = (state.awake, state.sessionsWaiting, state.call)
        state = IconState(connection, animates: animates)
        state.awake = awake
        state.sessionsWaiting = sessionsWaiting
        state.call = call
        draw()
    }

    /// How many sessions need a person on a host that notifies: any lights the orange dot, which is also the epics' attention (`IconState.sessionsWaiting`).
    func setSessionsWaiting(_ count: Int) {
        guard state.sessionsWaiting != count else { return }
        state.sessionsWaiting = count
        draw()
    }

    /// The Mac is being kept awake (or not): a small cup shows after the rest.
    func setAwake(_ awake: Bool) {
        guard state.awake != awake else { return }
        state.awake = awake
        draw()
    }

    /// The call under way, nil with none.
    func setCall(_ call: CallIcon?) {
        guard state.call != call else { return }
        state.call = call
        draw()
    }

    /// The setting, unless nobody can see the bar, the Mac saves power or it asks for less motion; `refreshPace` tells when that changes.
    private var animates: Bool {
        MainActor.assumeIsolated { iconAnimates(setting: store.animates, state: Viewing.shared.state, lowPower: Viewing.shared.lowPower, reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion) }
    }

    /// Draws again when whether it may move changed.
    func reloadSettings() {
        guard state.animates != animates else { return }
        state.animates = animates
        draw()
    }

    /// One line for the self-test log.
    var summary: String {
        "connected=\(state.connected) working=\(state.working) attention=\(state.attention) dot=\(state.dot) failed=\(state.failed) call=\(state.call.map { $0.asks ? "asks" : $0.time ?? "ringing" } ?? "none") width=\(item.length) trail=\(trailMoves ? "moving" : "still") awake=\(state.awake) sessionsWaiting=\(state.sessionsWaiting)"
    }

    private func color(_ color: NSColor) -> CGColor {
        var resolved = color.cgColor
        (item.button?.effectiveAppearance ?? NSApp.effectiveAppearance).performAsCurrentDrawingAppearance { resolved = color.cgColor }
        return resolved
    }

    private let cupWidth: CGFloat = 13

    /// A symbol as an image in `color`: a layer takes no tint from the system, so it is drawn in the resolved color.
    private func image(_ name: String, _ color: NSColor) -> CGImage? {
        let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold).applying(.init(paletteColors: [color])))
        var rect = NSRect(x: 0, y: 0, width: cupWidth, height: 12)
        return symbol?.cgImage(forProposedRect: &rect, context: nil, hints: nil)
    }

    /// The logo's parts as images, two pixels to the point (a display of one halves them): the first two paths of the drawing are the body, the other two its trail.
    static func logoParts() -> [CGImage] {
        guard let svg = brandMarkURL().flatMap({ try? String(contentsOf: $0, encoding: .utf8) }) else { return [] }
        let lines = svg.split(separator: "\n"), paths = lines.filter { $0.hasPrefix("<path") }
        guard let open = lines.first, paths.count == 4 else { return [] }
        return [paths[0] + paths[1], paths[2], paths[3]].compactMap { drawing in
            let image = NSImage(data: Data("\(open)\(drawing)</svg>".utf8))
            image?.size = NSSize(width: logoSize.width * 2, height: logoSize.height * 2)
            return image?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        }
    }

    private func width(_ string: String) -> CGFloat {
        ceil(NSAttributedString(string: string, attributes: [.font: font]).size().width)
    }

    private func write(_ string: String, in layer: CATextLayer, color: CGColor, x: CGFloat, width: CGFloat, thick: CGFloat, scale: CGFloat) {
        layer.string = string
        layer.font = font
        layer.fontSize = 12
        layer.foregroundColor = color
        layer.contentsScale = scale
        layer.frame = NSRect(x: x, y: (thick - 15) / 2, width: width + 1, height: 15)
    }

    private func draw() {
        let thick = NSStatusBar.system.thickness, scale = item.button?.window?.backingScaleFactor ?? 2
        let gap: CGFloat = 4, pad: CGFloat = 7
        var x: CGFloat = 4

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        let words = state.words()
        item.button?.setAccessibilityLabel(words.label)
        if item.button?.toolTip != words.tip { item.button?.toolTip = words.tip }

        for layer in logo {
            layer.frame = CGRect(origin: CGPoint(x: x, y: (thick - Self.logoSize.height) / 2), size: Self.logoSize)
            layer.backgroundColor = color(.labelColor)
        }
        if trailMoves != state.trailMoves {
            trailMoves = state.trailMoves
            Self.blink(logo[1], moves: trailMoves)
            Self.blink(logo[2], moves: trailMoves, late: 0.25)
        }
        // in the corner the logo leaves empty, on top of any state
        badge.isHidden = state.dot == false
        badge.frame = NSRect(x: x - 2.6, y: (thick + Self.logoSize.height) / 2 - 2.6, width: 6, height: 6)
        badge.backgroundColor = color(state.failed ? .systemRed : .systemOrange)
        x += Self.logoSize.width

        text.isHidden = state.working == 0
        if state.working > 0 {
            let count = "\(state.working)", countWidth = width(count)
            write(count, in: text, color: color(.labelColor), x: x + gap, width: countWidth, thick: thick, scale: scale)
            x += gap + countWidth
        }

        for layer in [pill, phone] { layer.isHidden = state.call == nil }
        callTime.isHidden = state.call?.time == nil
        if let call = state.call {
            // the pill has its own colors, the same in a light and a dark menu bar
            let ink: NSColor = call.asks ? .black : .white
            let green = NSColor.systemGreen.resolved(in: NSAppearance(named: .darkAqua) ?? NSApp.effectiveAppearance)
            let start = x + gap
            x = start + pad
            phone.contents = image(call.asks ? "hand.raised.fill" : "phone.fill", call.asks ? ink : green)
            phone.contentsScale = scale
            phone.frame = NSRect(x: x, y: (thick - 12) / 2, width: cupWidth, height: 12)
            x += cupWidth
            if let time = call.time {
                let timeWidth = width(time)
                write(time, in: callTime, color: ink.cgColor, x: x + gap, width: timeWidth, thick: thick, scale: scale)
                x += gap + timeWidth
            }
            x += pad
            pill.frame = NSRect(x: start, y: (thick - 18) / 2, width: x - start, height: 18)
            pill.backgroundColor = call.asks ? color(.systemOrange) : NSColor.callPill.cgColor
            pill.borderColor = NSColor.white.withAlphaComponent(call.asks ? 0 : 0.22).cgColor
        }
        if phoneMoves != state.phoneRings {
            phoneMoves = state.phoneRings
            Self.blink(phone, moves: phoneMoves)
        }

        cup.isHidden = state.awake == false
        if state.awake {
            cup.contents = image("cup.and.saucer.fill", .labelColor.resolved(in: item.button?.effectiveAppearance ?? NSApp.effectiveAppearance))
            cup.contentsScale = scale
            cup.frame = NSRect(x: x + gap, y: (thick - 12) / 2, width: cupWidth, height: 12)
            x += gap + cupWidth
        }

        item.length = x + 4
        host.frame = NSRect(x: 0, y: 0, width: x + 4, height: thick)
        CATransaction.commit()
    }

    /// Makes the layer fade out and back for ever, `late` seconds behind the others, or leaves it still and whole.
    static func blink(_ layer: CALayer, moves: Bool, late: Double = 0) {
        layer.removeAllAnimations()
        guard moves else { return }
        let blink = CAKeyframeAnimation(keyPath: "opacity")
        blink.values = [0.1, 1, 0.1]
        blink.duration = 0.9
        blink.timeOffset = late == 0 ? 0 : blink.duration - late
        blink.repeatCount = .infinity
        blink.calculationMode = .cubic
        // uncapped, the render server recomposes the translucent menu bar at the display rate and WindowServer goes from ~8% to ~55%
        blink.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 20, preferred: 20)
        layer.add(blink, forKey: "blink")
    }
}

private extension NSColor {
    /// The color as it is under `appearance`: a dynamic color such as `labelColor` is a different one in each.
    func resolved(in appearance: NSAppearance) -> NSColor {
        var resolved = self
        appearance.performAsCurrentDrawingAppearance { resolved = NSColor(cgColor: self.cgColor) ?? self }
        return resolved
    }
}
