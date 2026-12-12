import CarrierCore
import SwiftUI

extension EnvironmentValues {
    /// Whether the blocks of a step rise one after the other as it comes in: a step that came from a move does, the first one is just there.
    @Entry var onboardingRises = false
    /// Whether this is the step the person is on: the one that is leaving takes no key and is not read.
    @Entry var onboardingActive = true
}

/// How a step comes in or goes out. The one that leaves fades and blurs fast and shifts 28 pt toward the side it exits; the one that comes in starts a moment later,
/// slides in 56 pt from the side the move came from and sharpens. Reduce Motion is a plain crossfade.
struct OnboardingStepMotion: ViewModifier {
    enum Role { case arriving, leaving }

    let role: Role
    let direction: OnboardingDirection
    /// false for the step the flow opens on, which is already there.
    let moves: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Out of sight: where an arriving step starts and a leaving one ends.
    @State private var away: Bool

    init(role: Role, direction: OnboardingDirection, moves: Bool) {
        self.role = role
        self.direction = direction
        self.moves = moves
        _away = State(initialValue: role == .arriving && moves)
    }

    private var shift: CGFloat {
        let toTheLeft = (role == .arriving) == (direction == .back)
        return (role == .arriving ? 56 : 28) * (toTheLeft ? -1 : 1)
    }

    private var animation: Animation {
        switch (role, reduceMotion) {
        case (.arriving, false): .timingCurve(0.22, 0.8, 0.3, 1, duration: 0.42).delay(0.12)
        case (.arriving, true): .easeOut(duration: 0.25).delay(0.1)
        case (.leaving, false): .timingCurve(0.4, 0, 1, 1, duration: 0.16)
        case (.leaving, true): .easeIn(duration: 0.16)
        }
    }

    func body(content: Content) -> some View {
        content
            .opacity(away ? 0 : 1)
            .blur(radius: away && reduceMotion == false ? 8 : 0)
            .offset(x: away && reduceMotion == false ? shift : 0)
            .onAppear {
                let target = role == .leaving
                guard away != target else { return }
                withAnimation(animation) { away = target }
            }
    }
}

/// One block of a step rising into place, `order` places after the first: 45 ms apart, behind the step's own slide.
private struct OnboardingRise: ViewModifier {
    let order: Int
    @Environment(\.onboardingRises) private var rises
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var risen = false

    func body(content: Content) -> some View {
        let hidden = rises && risen == false
        content
            .opacity(hidden ? 0 : 1)
            .offset(y: hidden && reduceMotion == false ? 10 : 0)
            .onAppear {
                guard rises else { return }
                withAnimation(.timingCurve(0.22, 0.8, 0.3, 1, duration: 0.45).delay(0.12 + 0.045 * Double(order))) { risen = true }
            }
    }
}

extension View {
    func onboardingRise(_ order: Int) -> some View { modifier(OnboardingRise(order: order)) }
}
