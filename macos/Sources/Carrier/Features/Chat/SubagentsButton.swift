import CarrierCore
import CarrierUI
import SwiftUI

/// The round glass button, as tall as the toolbar's own buttons, in a session's header that counts its subagents: a robot and a count, with a turning arc while any launch runs,
/// and a small red dot when nothing runs and at least one failed.
struct SubagentsButton: View {
    let state: SubagentsButtonState
    let spoken: String
    /// Overrides whether the running arc moves; nil follows Reduce Motion.
    var moves: Bool? = nil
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
    private var running: Bool { if case .running = state { true } else { false } }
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
        .glassEffect(.regular, in: .capsule)
        .overlay { if running { RunningGlow(moves: moves) } }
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

/// The arc that turns round the button while a launch runs; it stands still with Reduce Motion unless `moves` says otherwise.
private struct RunningGlow: View {
    let moves: Bool?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GlowEdge(color: .thought, waiting: false, moves: moves ?? (reduceMotion == false), cornerRadius: ToolbarPillButton.toolbarHeight / 2)
            .allowsHitTesting(false)
    }
}

/// The Subagents button of the window's header with its list popover. It keeps the popover's own state and reads the shell itself: the window's toolbar is
/// made again on every event of a running session, and a popover anchored to a toolbar item that is made again closes at once.
struct SubagentsToolbarItem: View {
    let shell: WindowShell
    let windowHeight: CGFloat
    @State private var open = false

    var body: some View {
        SubagentsButton(state: shell.subagentsList.buttonState, spoken: shell.subagentsList.buttonSpoken(), open: open) { open.toggle() }
            .popover(isPresented: $open, arrowEdge: .bottom) {
                SubagentsListPopover(list: shell.subagentsList, maxHeight: SubagentsListPopover.allowedHeight(windowHeight: windowHeight)) { id in
                    open = false
                    shell.jumpToSubagent(id)
                }
            }
            // after the popover, so that it is anchored to the button and not to the button and its gap; the toolbar draws no gap between items
            // that hide their own glass, so Processes, when it follows, gets it from here
            .padding(.trailing, shell.processes == nil ? Tokens.Space.none : Tokens.Space.s8)
            .onChange(of: shell.selection) { open = false }
            .onChange(of: shell.subagents) { open = false }
            .onChange(of: shell.subagentsList.buttonState) { _, state in if state == .hidden { open = false } }
    }
}
