import CarrierCore
import CarrierUI
import SwiftUI

/// The Subagents segment of the header's capsule (`SessionHeaderCluster`), as tall as the header's round buttons, in a session's header that counts its subagents: a robot and a count, and
/// a small red dot when nothing runs and at least one failed. The capsule's glass and the arc that turns round it while any launch runs are the capsule's, not this button's.
struct SubagentsButton: View {
    let state: SubagentsButtonState
    let spoken: String
    /// Whether the list popover is open.
    var open = false
    let action: () -> Void

    // as the Processes button has it, and nothing else read from the environment: a button that reads the theme or Reduce Motion in its own body was
    // redrawn when the pointer left it for the popover that its own click opens, and the popover closed with it
    @State private var hovered = false
    @Environment(\.isEnabled) private var enabled

    /// `.hidden` is never drawn (the header leaves the button out), so its 0 is only there to have a number.
    private var count: Int {
        switch state {
        case .hidden: 0
        case .running(let count): count
        case .quiet(let total, _): total
        }
    }
    private var failed: Bool { if case .quiet(_, let failed) = state { failed } else { false } }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Space.s5) {
                Glyph(.robot, size: ToolbarPillButton.toolbarGlyph)
                Text("\(count)").scaledFont(14, weight: .medium).monospacedDigit()
                if failed { FailedMark() }
            }
            .padding(.horizontal, Tokens.Space.s14)
            .frame(height: ToolbarPillButton.toolbarHeight)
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
