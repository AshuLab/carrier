import CarrierCore
import CarrierUI
import SwiftUI

/// The Subagents and the Processes segments of the header's capsule (`SessionHeaderCluster`), as tall as the header's round buttons: the icon, the number that run now and, smaller
/// and grey beside it, a check and the number that ended. While something runs the segment is tinted with the accent and so is its icon; with nothing running it is grey and still.
/// A small red dot follows when nothing runs and one failed. The capsule's glass and the arc that turns round it while a subagent runs are the capsule's, not this button's.
struct BackgroundSegment: View {
    let icon: AppIcon
    let counts: BackgroundCounts
    let spoken: String
    /// Whether the list popover is open.
    var open = false
    let action: () -> Void

    // nothing read from the environment here: a button that reads the theme or Reduce Motion in its own body was redrawn when the pointer left it for the popover
    // that its own click opens, and the popover closed with it; the tint is drawn by a view of its own
    @State private var hovered = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Space.s5) {
                SegmentGlyph(icon: icon, running: counts.isRunning)
                Text("\(counts.running)").scaledFont(14, weight: .medium).monospacedDigit().foregroundStyle(counts.isRunning ? .primary : .secondary)
                if counts.finished > 0 {
                    HStack(spacing: Tokens.Space.s1) {
                        Glyph(.check, size: 10, bold: true)
                        Text("\(counts.finished)").scaledFont(12, weight: .medium).monospacedDigit()
                    }
                    .foregroundStyle(.tertiary)
                }
                if counts.showsFailure { FailedMark() }
            }
            .padding(.horizontal, Tokens.Space.s14)
            .frame(height: ToolbarPillButton.toolbarHeight)
            .background(SegmentTint(running: counts.isRunning))
            .background(Capsule().fill(Color.primary.opacity((hovered || open) && enabled ? 0.1 : 0)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .opacity(enabled ? 1 : 0.5)
        .animation(.easeOut(duration: 0.12), value: hovered)
        .help(spoken)
        .accessibilityLabel(spoken)
    }
}

/// The icon of a segment: the accent while something runs, grey otherwise.
private struct SegmentGlyph: View {
    let icon: AppIcon
    let running: Bool
    @Environment(\.pieceTheme) private var theme

    var body: some View {
        Glyph(icon, size: ToolbarPillButton.toolbarGlyph).foregroundStyle(running ? theme.accent : Color.secondary)
    }
}

/// The soft accent behind a segment while something runs.
private struct SegmentTint: View {
    let running: Bool
    @Environment(\.pieceTheme) private var theme

    var body: some View { Capsule().fill(running ? theme.accent.opacity(0.14) : .clear) }
}

/// The failure beside the count: a red dot, or a shape when the person asked for states by shape, as in the list's rows.
private struct FailedMark: View {
    @Environment(\.pieceTheme) private var theme

    var body: some View {
        Group {
            if theme.statesByShape {
                StateMark(shape: .problem, size: 10).foregroundStyle(.red)
            } else {
                Circle().fill(Color.red).frame(width: 6, height: 6)
            }
        }
        .accessibilityHidden(true)
    }
}
