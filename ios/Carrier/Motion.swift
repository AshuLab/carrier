import SwiftUI
import UIKit

/// Reduce Motion for the app's own movement: what slides, scales or eases is a fade, or nothing, when the person asks for less motion. The shared pieces (`CarrierUI`) read `accessibilityReduceMotion` themselves.
extension View {
    /// `animation(_:value:)` that does nothing while Reduce Motion is on.
    func smoothly<Value: Equatable>(_ duration: Double = 0.25, value: Value) -> some View { modifier(Smoothly(duration: duration, value: value)) }

    /// `transition(_:)` that is a fade while Reduce Motion is on.
    func moving(_ transition: AnyTransition) -> some View { modifier(Moving(transition: transition)) }
}

/// `withAnimation(.smooth)` that does not animate while Reduce Motion is on.
@MainActor func withSmooth<Result>(_ duration: Double = 0.25, _ body: () throws -> Result) rethrows -> Result {
    try withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .smooth(duration: duration), body)
}

private struct Smoothly<Value: Equatable>: ViewModifier {
    let duration: Double
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View { content.animation(reduceMotion ? nil : .smooth(duration: duration), value: value) }
}

private struct Moving: ViewModifier {
    let transition: AnyTransition
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View { content.transition(reduceMotion ? .opacity : transition) }
}
