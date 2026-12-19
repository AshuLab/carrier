import CarrierCore
import SwiftUI

/// Opens or folds a step. The change is animated here, where it is made, and not by an `.animation` on the card: the feed is a lazy stack,
/// which only moves what is under a card smoothly when the whole update is in the transaction; with the animation on the card alone the
/// card faded while everything under it jumped to its place in one frame.
@MainActor public func flip(_ key: String, in flipped: Binding<Set<String>>) {
    withAnimation(reduceMotionOn ? nil : .smooth(duration: 0.35)) {
        if flipped.wrappedValue.insert(key).inserted == false { flipped.wrappedValue.remove(key) }
    }
}

/// Opens or folds a part of a card. The change is animated here, as the tool group does (a lazy feed moves what is
/// under a card smoothly only when the whole update is in the transaction).
@MainActor public func flipCard(_ change: () -> Void) {
    withAnimation(reduceMotionOn ? nil : .smooth(duration: 0.3), change)
}

extension Color {
    /// The timer of a slow call: the system's amber on dark, a deeper one on light, where the system's is too pale to read.
    public static let slowCall = Color(Tokens.Status.slowCall)
}
