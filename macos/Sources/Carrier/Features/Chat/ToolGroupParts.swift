import CarrierCore
import CarrierUI
import SwiftUI

/// Opens or folds a step. The change is animated here, where it is made, and not by an `.animation` on the card: the feed is a lazy stack,
/// which only moves what is under a card smoothly when the whole update is in the transaction; with the animation on the card alone the
/// card faded while everything under it jumped to its place in one frame.
func flip(_ key: String, in flipped: Binding<Set<String>>) {
    let animation: Animation? = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .smooth(duration: 0.35)
    withAnimation(animation) {
        if flipped.wrappedValue.insert(key).inserted == false { flipped.wrappedValue.remove(key) }
    }
}

extension Color {
    /// The timer of a slow call: the system's amber on dark, a deeper one on light, where the system's is too pale to read.
    static let slowCall = Color(Tokens.Status.slowCall)
}
