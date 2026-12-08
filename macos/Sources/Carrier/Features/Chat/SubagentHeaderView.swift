import CarrierCore
import CarrierUI
import SwiftUI

// The pieces of the window's header (`PanelHeader.swift` places them) the pages share: the title over the line that says what it is, and while a subagent view is open
// its state. The header is as high as the round glass buttons beside it, whatever the title: what does not fit is cut, never wrapped.

/// The title of the window's header over its line: a page's name over what it counts, or the subagent's description over "Explore · Subagent of <the session's title>".
/// With no line the title is alone, centred.
struct HeaderTitle: View {
    /// As high as the round glass buttons of the header.
    static let height: CGFloat = 34

    /// The bases of the two lines. They follow the person's text size up to 14 and 12 pt and no further: past that the two lines are taller than the
    /// round buttons (39 pt at 130 %) and spill out of the header, which the system's own title, that does not scale, never did.
    static func bases(percent: Int) -> (title: CGFloat, subtitle: CGFloat) {
        (min(13, 14 * 100 / CGFloat(percent)), min(11, 12 * 100 / CGFloat(percent)))
    }

    let title: String
    let subtitle: String
    @Environment(\.textScale) private var textScale

    var body: some View {
        let bases = Self.bases(percent: textScale.percent)
        VStack(alignment: .leading, spacing: Tokens.Space.s1) {
            Text(title).scaledFont(bases.title, weight: .semibold).lineLimit(1).truncationMode(.tail)
            if subtitle.isEmpty == false {
                Text(subtitle).scaledFont(bases.subtitle).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
            }
        }
        .frame(height: Self.height, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// The first segment of a subagent view's capsule (`SessionHeaderCluster`): Running with its timer, Finished with its duration, Failed or Stopped, with the mark of its state, as tall as the
/// header's round buttons. The capsule's glass, and the arc that turns round it while the subagent runs, are the capsule's.
struct SubagentStateSegment: View {
    let header: SubagentHeader
    /// The time the timer reads instead of the clock; a test sets it.
    var clock: Date?

    var body: some View {
        HStack(spacing: Tokens.Space.s6) {
            mark.frame(width: 10, height: 10)
            if header.state == .running {
                TickingTimeline(every: 1) { context in words(Int((clock ?? context.date).timeIntervalSince1970 * 1000)) }
            } else {
                words(0)
            }
        }
        .scaledFont(14, weight: .medium).monospacedDigit()
        .padding(.horizontal, Tokens.Space.s14).frame(height: ToolbarPillButton.toolbarHeight)
        .accessibilityElement(children: .combine)
    }

    private func words(_ now: Int) -> some View { Text(header.stateWords(now: now)).lineLimit(1).fixedSize() }

    @ViewBuilder private var mark: some View {
        switch header.state {
        case .running: SpinningRing(diameter: 9, lineWidth: 1.5, color: .secondaryLabelColor)
        case .completed: Circle().fill(Color.green)
        case .failed: Circle().fill(Color.red)
        case .stopped: RoundedRectangle(cornerRadius: Tokens.Radius.hair).fill(Color.secondary).padding(Tokens.Space.s1)
        }
    }
}

/// The last segment of a running subagent's capsule: Stop, its square in red, the way the other segments are buttons (a round fill under the pointer).
struct SubagentStopSegment: View {
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Space.s6) {
                Glyph(.stopFilled, size: 13).foregroundStyle(.red)
                Text(Copy.epicsToolbarStop()).scaledFont(14, weight: .medium)
            }
            .padding(.horizontal, Tokens.Space.s14)
            .frame(height: ToolbarPillButton.toolbarHeight)
            .background(Capsule().fill(Color.primary.opacity(hovered ? 0.1 : 0)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.12), value: hovered)
        .help(Copy.epicsToolbarStopSubagentHelp())
    }
}
