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

// MARK: parts

/// The lead of the line: what the agent is doing, or how the run ended.
struct LeadView: View {
    let lead: ChatToolGroupView.Lead

    var body: some View {
        Group {
            switch lead {
            case .spark: Twinkle()
            case .ring: SpinningRing(diameter: 11, lineWidth: 1.5, color: .secondaryLabelColor)
            case .waiting: Circle().fill(Color.attention).frame(width: 8, height: 8).shadow(color: Color.attention.opacity(0.6), radius: 3)
            case .done: DoneMark()
            case .stopped: Glyph(.stopFilled, size: 8).foregroundStyle(.secondary)
            case .failed: StateMark(shape: .problem, size: 12).foregroundStyle(.red)
            case .none: EmptyView()
            }
        }
        .frame(width: 16, height: 16)
    }
}

/// The tick a run leaves when it ends: it bounces once.
struct DoneMark: View {
    @State private var ticks = 0

    var body: some View {
        Glyph(.checkCircleFilled, size: 12).foregroundStyle(.green)
            .glyphKick(ticks)
            .onAppear { ticks += 1 }
    }
}

extension Color {
    /// The timer of a slow call: the system's amber on dark, a deeper one on light, where the system's is too pale to read.
    static let slowCall = Color(Tokens.Status.slowCall)
}
