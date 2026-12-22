import CarrierCore
import SwiftUI

/// How the screens of a `PushTrail` change places.
public enum PushMotion {
    /// A navigation's push: forward, the new screen comes in from the trailing edge over the whole width while the old one moves 28 % to the leading side and fades;
    /// back, the other way round. With Reduce Motion it is `fade`.
    case slide
    /// The old one fades out and the new one fades in a moment later, both in place.
    case fade

    /// How long after a change nothing of it moves any more: when to `settle` the trail.
    public static let settles = Duration.milliseconds(400)
}

/// The screens of a `PushTrail` on top of each other in one place and clipped to it: the one coming in and the ones going out. A screen that goes out takes no click and is not read;
/// `content` is told whether its screen is the one the person is on, for what would still answer (a key shortcut).
public struct PushLayers<Screen: PushScreen, Content: View>: View {
    let trail: PushTrail<Screen>
    let motion: PushMotion
    let content: (Screen, Bool) -> Content

    public init(_ trail: PushTrail<Screen>, motion: PushMotion, @ViewBuilder content: @escaping (Screen, Bool) -> Content) {
        self.trail = trail
        self.motion = motion
        self.content = content
    }

    public var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                ForEach(trail.layers) { layer in
                    content(layer.screen, layer.leaving == false)
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
                        .modifier(PushStep(leaving: layer.leaving, direction: layer.direction, motion: motion, width: proxy.size.width))
                        .allowsHitTesting(layer.leaving == false)
                        .accessibilityHidden(layer.leaving)
                        // what goes out is drawn over what comes in
                        .zIndex(layer.leaving ? 1 : 0)
                }
            }
        }
        .clipped()
    }
}

/// Where one screen of `PushLayers` is: in place, about to come in, or gone out.
private struct PushStep: ViewModifier {
    let leaving: Bool
    let direction: PushDirection?
    let motion: PushMotion
    let width: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// false until a screen that moves in has started to.
    @State private var arrived: Bool

    init(leaving: Bool, direction: PushDirection?, motion: PushMotion, width: CGFloat) {
        self.leaving = leaving
        self.direction = direction
        self.motion = motion
        self.width = width
        _arrived = State(initialValue: direction == nil)
    }

    private var slides: Bool { motion == .slide && reduceMotion == false }
    private var away: Bool { leaving || arrived == false }

    /// Out of place, as a share of the width.
    private var shift: CGFloat {
        guard away, slides else { return 0 }
        // the side the deeper screen is on: the new one of a push and the old one of a way back cross the whole width
        let trailing = leaving == (direction == .back)
        return trailing ? 1 : -0.28
    }

    /// The screen that crosses the whole width keeps its ink; the one that moves a little fades.
    private var opacity: Double { away && shift != 1 ? 0 : 1 }

    private var animation: Animation {
        if slides { return .timingCurve(0.22, 0.8, 0.3, 1, duration: 0.34) }
        return leaving ? .timingCurve(0.4, 0, 1, 1, duration: 0.18) : .timingCurve(0.22, 0.8, 0.3, 1, duration: 0.28).delay(0.1)
    }

    func body(content: Content) -> some View {
        content
            .opacity(opacity)
            .offset(x: shift * width)
            // only a move of the screen starts these (not `animation(_:body:)`, which leaves an offset to jump)
            .animation(animation, value: leaving)
            .animation(animation, value: arrived)
            .onAppear { arrived = true }
    }
}
