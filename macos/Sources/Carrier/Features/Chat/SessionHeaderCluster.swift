import CarrierCore
import CarrierUI
import SwiftUI

/// The counts of a session's header as one glass capsule with a hairline between them (`SeparatedButtons`, which fades it while the pointer is over either button): the Subagents button and, when the session has a background process, the
/// Processes button. Each is its own button with its own popover; the capsule is drawn once, and the arc turns round all of it while any subagent launch runs.
/// It keeps the popovers' state and reads the shell itself: the header is made again on every event of a running session, and a popover anchored to a
/// view that is made again closes at once.
struct SessionHeaderCluster: View {
    let shell: WindowShell
    /// The subagent view that is open, if one is: its state is the capsule's first segment and, while it runs and can be stopped, Stop its last.
    var subagent: SubagentHeader?
    /// Overrides whether the running arc moves; nil follows Reduce Motion.
    var moves: Bool?
    @State private var subagentsOpen = false
    @State private var processesOpen = false

    /// Whether the session has anything for the capsule: the window leaves the item out when not.
    static func shows(_ shell: WindowShell, subagent: SubagentHeader? = nil) -> Bool {
        subagent != nil || shell.subagentsList.buttonState != .hidden || shell.processes != nil
    }

    var body: some View {
        let state = shell.subagentsList.buttonState
        let card = shell.processes
        SeparatedButtons {
            if let subagent { SubagentStateSegment(header: subagent) }
            if state != .hidden {
                SubagentsButton(state: state, spoken: shell.subagentsList.buttonSpoken(), open: subagentsOpen) { subagentsOpen.toggle() }
                    .popover(isPresented: $subagentsOpen, arrowEdge: .bottom) {
                        SubagentsListPopover(list: shell.subagentsList) { id in
                            subagentsOpen = false
                            shell.jumpToSubagent(id)
                        }
                    }
            }
            if let card {
                ProcessesButton(card: card, open: processesOpen) { processesOpen.toggle() }
                    .popover(isPresented: $processesOpen, arrowEdge: .bottom) {
                        ProcessesListPopover(
                            card: card,
                            stopAll: { shell.perform(.conversation(.stopProcesses)) },
                            stopOne: { id in shell.perform(.conversation(.stopProcess(id))) }
                        )
                    }
            }
            if let subagent, subagent.canStop { SubagentStopSegment { shell.perform(.conversation(.stopSubagent)) } }
        }
        .glassSurface(in: .capsule)
        .overlay { if case .running = state { RunningGlow(moves: moves) } else if subagent?.state == .running { RunningGlow(moves: moves) } }
        .onChange(of: shell.selection) { subagentsOpen = false }
        .onChange(of: shell.subagents) { subagentsOpen = false }
        .onChange(of: state) { _, state in if state == .hidden { subagentsOpen = false } }
        .onChange(of: card == nil) { _, gone in if gone { processesOpen = false } }
    }
}

/// The arc that turns round the capsule while a launch runs; it stands still with Reduce Motion unless `moves` says otherwise.
private struct RunningGlow: View {
    let moves: Bool?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GlowEdge(color: .thought, waiting: false, moves: moves ?? (reduceMotion == false), cornerRadius: ToolbarPillButton.toolbarHeight / 2)
            .allowsHitTesting(false)
    }
}
