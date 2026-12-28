import CarrierCore
import CarrierUI
import SwiftUI

// The pieces of the window's header (`PanelHeader.swift` places them) the pages share: the title in its line, and while a subagent view is open its state.

/// The title of the window's header, all in one line: what it belongs to (a session's project) before it and, quiet after it, what a page counts, the session's worktree or whose subagent it is.
/// What does not fit is cut, never wrapped, and the quiet words are the first to go.
struct HeaderTitle: View {
    let title: String
    var subtitle = ""
    /// The session whose project goes first.
    var of: SessionRow?

    var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            if let of {
                ProjectIcon(base: of.base, host: of.host, name: of.workspace, colorKey: projectColorKey(of.base), scratch: of.scratch, side: 20, solid: true).accessibilityHidden(true)
            }
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s6) {
                if let of {
                    Group {
                        Text(of.workspace).foregroundStyle(.secondary)
                        Text(verbatim: "/").foregroundStyle(.tertiary).accessibilityHidden(true)
                    }
                    .scaledFont(13).layoutPriority(2)
                }
                Text(title).scaledFont(13, weight: .semibold).layoutPriority(1)
                if subtitle.isEmpty == false { Text(subtitle).scaledFont(11).foregroundStyle(.secondary).padding(.leading, Tokens.Space.s4) }
            }
            .lineLimit(1).truncationMode(.tail)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The first segment of a subagent view's capsule (`SessionHeaderCluster`): Running with its timer, Finished with its duration, Failed or Stopped, with the mark of its state, as tall as the
/// header's buttons. The capsule's glass and the arc that turns round it while the subagent runs are the capsule's.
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
        .scaledFont(13, weight: .medium).monospacedDigit()
        .padding(.horizontal, Tokens.Space.s10).frame(height: HeaderMetrics.itemHeight)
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

/// The last segment of a running subagent's capsule: Stop, its square in red, the way the other segments are buttons.
struct SubagentStopSegment: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                Text(Copy.epicsToolbarStop())
            } icon: {
                Glyph(.stopFilled, size: 13).foregroundStyle(.red)
            }
        }
        .buttonStyle(.carrier(.ghost, size: .regular, tint: .primary))
        .help(Copy.epicsToolbarStopSubagentHelp())
    }
}
