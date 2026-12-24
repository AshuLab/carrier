import CarrierCore
import CarrierUI
import SwiftUI

/// The background work of a chat as one glass capsule in its bar, between the title and the `…`: a segment for each kind that exists, each its own button to its own page (`BackgroundPageScreen`), with a hairline between them. A segment that has something running
/// draws its icon in the accent and how many run, and the arc of light turns round the capsule's border (`GlowEdge`, still with Reduce Motion); one with only ended things left is its icon alone, grey and still, the way into the page where they are read. Nothing in it spins,
/// counts what ended or says a failure: the page has them. In a subagent's view the capsule starts with its state and, while it runs and the host can stop it, ends with Stop.
struct BackgroundCapsuleView: View {
    let capsule: BackgroundCapsule
    /// The subagent view that is open: its state is the first segment.
    var subagent: SubagentHeader?
    var stop: (() -> Void)?
    var stopOff = false
    let open: (BackgroundKind) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pieceTheme) private var theme

    static let height: CGFloat = 40

    var body: some View {
        SeparatedButtons(height: 20) {
            if let subagent { SubagentStateSegment(header: subagent) }
            ForEach(capsule.segments) { segment in
                Button { open(segment.kind) } label: { label(segment) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(segment.spoken())
            }
            if let stop {
                Button(action: stop) {
                    HStack(spacing: Tokens.Space.s6) {
                        Glyph(.stopFilled, size: 11).foregroundStyle(.red)
                        Text(Copy.epicsToolbarStop()).scaledFont(15, weight: .medium)
                    }
                    .padding(.horizontal, Tokens.Space.s14).frame(height: Self.height).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Copy.epicsToolbarStopSubagentHelp())
                .disabled(stopOff).opacity(stopOff ? 0.4 : 1)
            }
        }
        .frame(height: Self.height)
        .glassSurface(in: Capsule())
        .overlay {
            if capsule.isRunning || subagent?.state == .running {
                GlowEdge(color: .thought, waiting: false, moves: reduceMotion == false, cornerRadius: Self.height / 2).allowsHitTesting(false)
            }
        }
        .fixedSize()
    }

    private func label(_ segment: CapsuleSegment) -> some View {
        HStack(spacing: Tokens.Space.s5) {
            Glyph(segment.kind.icon, size: 17).foregroundStyle(segment.showsNumber ? theme.accent : Color.secondary)
            if segment.showsNumber { Text("\(segment.running)").scaledFont(16, weight: .semibold).monospacedDigit().foregroundStyle(.primary) }
        }
        .padding(.horizontal, Tokens.Space.s14).frame(height: Self.height).contentShape(Rectangle())
    }
}

/// The first segment of a subagent's capsule: how it stands (Running with a timer, Finished with how long it took, Failed, Stopped) with the mark of its state.
struct SubagentStateSegment: View {
    let header: SubagentHeader

    var body: some View {
        HStack(spacing: Tokens.Space.s6) {
            mark.frame(width: 10, height: 10)
            if header.state == .running {
                TickingTimeline(every: 1) { context in words(Int(context.date.timeIntervalSince1970 * 1000)) }
            } else {
                words(0)
            }
        }
        .scaledFont(15, weight: .medium).monospacedDigit()
        .padding(.horizontal, Tokens.Space.s14).frame(height: BackgroundCapsuleView.height)
        .accessibilityElement(children: .combine)
    }

    private func words(_ now: Int) -> some View { Text(header.stateWords(now: now)).lineLimit(1).fixedSize() }

    @ViewBuilder private var mark: some View {
        switch header.state {
        case .running: Circle().fill(Color.thought)
        case .completed: Circle().fill(Color.green)
        case .failed: Circle().fill(Color.red)
        case .stopped: RoundedRectangle(cornerRadius: Tokens.Radius.hair).fill(Color.secondary).padding(Tokens.Space.s1)
        }
    }
}
