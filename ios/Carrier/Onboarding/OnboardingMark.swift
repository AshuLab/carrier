import CarrierCore
import CarrierUI
import SwiftUI

/// Where a screen wants the mark. One mark is drawn over the screens, so it travels from one to the next.
private struct MarkSlots: SwiftUI.PreferenceKey {
    static var defaultValue: [OnboardingScreen: Anchor<CGRect>] { [:] }

    static func reduce(value: inout [OnboardingScreen: Anchor<CGRect>], nextValue: () -> [OnboardingScreen: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// The place of the mark on `screen`, `width` points wide.
struct MarkSlot: View {
    let screen: OnboardingScreen
    let width: CGFloat

    var body: some View {
        Color.clear.frame(width: width, height: width * 243 / 498).anchorPreference(key: MarkSlots.self, value: .bounds) { [screen: $0] }
    }
}

extension View {
    /// Draws the mark in the slot `screen` has; with `assemble` it first flies in, as on the splash.
    func travellingMark(to screen: OnboardingScreen, assemble: Bool) -> some View {
        modifier(TravellingMark(screen: screen, assemble: assemble))
    }
}

private struct TravellingMark: ViewModifier {
    let screen: OnboardingScreen
    let assemble: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlayPreferenceValue(MarkSlots.self) { slots in
            GeometryReader { proxy in
                if let anchor = slots[screen] {
                    let slot = proxy[anchor]
                    AssemblingMark(assemble: assemble)
                        .frame(width: slot.width, height: slot.height)
                        .position(x: slot.midX, y: slot.midY)
                        .animation(reduceMotion ? nil : .timingCurve(0.3, 0.9, 0.2, 1, duration: 0.9), value: screen)
                }
            }
            .clipped()
            .allowsHitTesting(false)
        }
    }
}

/// The mark in its four pieces; with `assemble` they fly in from the right, nose first, and lock together in 1.4 s. Still with Reduce Motion.
struct AssemblingMark: View {
    var assemble = false
    @State private var landed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// For the wing, the hull and the two wakes: how far to the right each starts (in the drawing's units, 498 wide) and after how long.
    private static let flights: [(from: CGFloat, delay: Double)] = [(420, 0.1), (360, 0), (520, 0.3), (620, 0.4)]

    var body: some View {
        let there = landed || assemble == false || reduceMotion
        GeometryReader { proxy in
            ZStack {
                ForEach(Array(zip(BrandMark.pieces, Self.flights).enumerated()), id: \.offset) { _, piece in
                    Image(uiImage: piece.0).renderingMode(.template).resizable().scaledToFit()
                        .offset(x: there ? 0 : piece.1.from * proxy.size.width / 498)
                        .opacity(there ? 1 : 0)
                        .animation(.timingCurve(0.16, 0.9, 0.2, 1, duration: 1).delay(piece.1.delay), value: landed)
                }
            }
        }
        .onAppear { landed = true }
        .accessibilityHidden(true)
    }
}

/// The splash: the mark flies in at the middle and the name comes up under it.
struct SplashContent: View {
    var body: some View {
        VStack(spacing: Tokens.Space.s20) {
            MarkSlot(screen: .splash, width: 250)
            Text(verbatim: "CARRIER").font(.system(size: 22, weight: .bold)).kerning(6).rise(0, after: 0.8).accessibilityLabel(Text(verbatim: "Carrier"))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The splash over the app of a person who is already set up: only at a cold launch.
struct SplashCover: View {
    var body: some View {
        SplashContent()
            .travellingMark(to: .splash, assemble: true)
            .background(Color(.systemBackground).ignoresSafeArea())
            .themedWindowBackground()
    }
}

enum Splash {
    /// How long it stays before it leaves.
    static let length = Duration.seconds(1.5)
    /// Every launch from closed; fixture mode's screens open at once unless `--fixture-splash` asks for it.
    static var wanted: Bool { CommandLine.arguments.contains("--fixture") == false || CommandLine.arguments.contains("--fixture-splash") }
}

/// The wakes that run past the cruising mark, and the two short trails behind it. Nothing with Reduce Motion.
struct Wakes: View {
    /// Whether the two trails at the mark's tail are drawn too.
    var trails = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pieceTheme) private var theme

    /// Height in the band, length, seconds to cross and seconds ahead.
    private static let lines: [(y: CGFloat, length: CGFloat, period: Double, ahead: Double)] = [(3, 90, 2.6, 0), (58, 160, 1.9, 0.7), (98, 60, 3.2, 0.3), (168, 130, 2.2, 1.1), (203, 80, 2.9, 0.5)]

    var body: some View {
        if reduceMotion == false {
            TimelineView(.animation) { timeline in
                Canvas { context, size in
                    let now = timeline.date.timeIntervalSinceReferenceDate
                    for line in Self.lines {
                        let phase = ((now + line.ahead) / line.period).truncatingRemainder(dividingBy: 1)
                        let x = -line.length - 100 + phase * (size.width + line.length + 140)
                        draw(context, CGRect(x: x, y: line.y, width: line.length, height: 2), [.clear, theme.accent.opacity(0.55), .clear])
                    }
                    guard trails else { return }
                    let left = (size.width - 250) / 2
                    for (index, place) in [CGPoint(x: left + 251, y: 177), CGPoint(x: left + 265, y: 197)].enumerated() {
                        let beat = 0.5 - 0.5 * cos((now / 1.1 - Double(index) * 0.4) * 2 * .pi)
                        draw(context, CGRect(x: place.x, y: place.y, width: 50 + 46 * beat, height: 3), [.primary.opacity(0.2 + 0.3 * beat), .clear])
                    }
                }
            }
            .frame(height: 240)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func draw(_ context: GraphicsContext, _ rect: CGRect, _ colors: [Color]) {
        context.fill(
            Path(roundedRect: rect, cornerRadius: rect.height / 2),
            with: .linearGradient(Gradient(colors: colors), startPoint: CGPoint(x: rect.minX, y: rect.midY), endPoint: CGPoint(x: rect.maxX, y: rect.midY)))
    }
}
