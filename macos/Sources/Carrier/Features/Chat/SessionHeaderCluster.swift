import CarrierCore
import CarrierUI
import SwiftUI

/// The counts of a view's header as one glass capsule with a hairline between them (`SeparatedButtons`, which fades it while the pointer is over either button): the Subagents
/// segment, the Provider runs and Sessions segments and the Processes segment, each shown while it has something running or finished (Provider runs and Sessions only while one runs), and each its own button with its own popover under it. A view counts only what it launched: the
/// conversation, what the main agent did and what the chat handed to other sessions (read from the host's list, `HandedOverLists`); a subagent's view, what that subagent did. The capsule is drawn once, and the arc turns round all of it while anything it counts runs.
/// It keeps the popovers' state and reads the shell itself: the header is made again on every event of a running session, and a popover anchored to a
/// view that is made again closes at once.
struct SessionHeaderCluster: View {
    let shell: WindowShell
    /// The subagent view that is open, if one is: its state is the capsule's first segment and, while it runs and can be stopped, Stop its last.
    var subagent: SubagentHeader?
    /// Overrides whether the running arc moves; nil follows Reduce Motion.
    var moves: Bool?
    /// What the open chat handed to other sessions (`handedOver`), read once by the window for both whether the capsule shows and what it draws.
    var handed: (lists: HandedOverLists, host: String)?
    @State fileprivate var subagentsOpen = false
    @State fileprivate var processesOpen = false
    @State fileprivate var runsOpen = false
    @State fileprivate var createdOpen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Whether the view has anything for the capsule: the window leaves the item out when not.
    @MainActor static func shows(_ shell: WindowShell, subagent: SubagentHeader? = nil, handed: HandedOverLists? = nil) -> Bool {
        subagent != nil || shell.subagentsList.counts.isVisible || shell.processes != nil || handed?.isVisible == true
    }

    /// What the open chat handed to other sessions, with the host that lists them; nil when the open page is not a session or a subagent's view is over it.
    /// `sessions` is the host's list of a host (what a test replaces); without it the lists are made once for each read of the host's sessions, since the window asks at every redraw and making them walks the whole list.
    @MainActor static func handedOver(_ shell: WindowShell, sessions: (@MainActor (String) -> [SessionRecord])? = nil) -> (lists: HandedOverLists, host: String)? {
        guard case .session(let key) = shell.selection, shell.subagents.isEmpty else { return nil }
        if let sessions { return (HandedOverLists(of: key.id, in: sessions(key.host)), key.host) }
        guard let read = HostConnections.shared.connection(for: key.host)?.sessions?.readAt else { return (HandedOverLists(of: key.id, in: []), key.host) }
        let connections = HostConnections.shared
        let wanted = HandedKey(session: key.id, host: key.host, read: read, others: connections.shown.map { $0.sessions?.readAt })
        return (handedLists(wanted) { HandedOverLists(of: key.id, in: ReferenceCatalog.of(key.host).sessions, connections: connections) }, key.host)
    }

    /// The lists kept for `key`, or the ones `make` makes when the session, the host or the read of its sessions is not the one they were made for.
    @MainActor static func handedLists(_ key: HandedKey, make: () -> HandedOverLists) -> HandedOverLists {
        if let kept = handedKept, kept.key == key { return kept.lists }
        let lists = make()
        handedKept = (key, lists)
        return lists
    }

    struct HandedKey: Equatable {
        let session: String
        let host: String
        let read: Date
        /// The reads of every host, since a session created on one is read from its list.
        var others: [Date?] = []
    }
    /// The last lists made, with the read of the host's sessions they were made from.
    @MainActor private static var handedKept: (key: HandedKey, lists: HandedOverLists)?

    var body: some View {
        let list = shell.subagentsList
        let counts = list.counts
        let card = shell.processes
        let handed = subagent == nil ? self.handed : nil
        let runs = handed?.lists.runs ?? .empty
        let created = handed?.lists.sessions ?? .empty
        SeparatedButtons {
            if let subagent { SubagentStateSegment(header: subagent) }
            if counts.isVisible {
                BackgroundSegment(icon: .robot, counts: counts, spoken: list.buttonSpoken(), open: subagentsOpen) { subagentsOpen.toggle() }
                    .transition(segmentTransition)
                    .popover(isPresented: $subagentsOpen, arrowEdge: .bottom) {
                        SubagentsListPopover(
                            list: list,
                            select: { id in
                                subagentsOpen = false
                                shell.jumpToSubagent(id)
                            },
                            stopOne: { task in shell.perform(.conversation(.stopTask(task))) },
                            stopAll: { shell.perform(.conversation(.stopSubagents)) },
                            clear: { shell.perform(.conversation(.clearSubagents)) }
                        )
                    }
            }
            if runs.isVisible, let host = handed?.host {
                BackgroundSegment(icon: .cpu, counts: runs.counts, spoken: runs.runsSpoken(), open: runsOpen) { runsOpen.toggle() }
                    .transition(segmentTransition)
                    .popover(isPresented: $runsOpen, arrowEdge: .bottom) {
                        HandedOverListPopover(list: runs, spoken: Copy.chatProviderRunsListSpoken(), opens: Copy.chatProviderRunOpensHint(), host: host) { open($0.id, host: host) }
                    }
            }
            if created.isVisible, let host = handed?.host {
                BackgroundSegment(icon: .messages, counts: created.counts, spoken: created.sessionsSpoken(), open: createdOpen) { createdOpen.toggle() }
                    .transition(segmentTransition)
                    .popover(isPresented: $createdOpen, arrowEdge: .bottom) {
                        HandedOverListPopover(list: created, spoken: Copy.chatCreatedSessionsListSpoken(), opens: Copy.chatCreatedSessionOpensHint(), host: host) { open($0.id, host: $0.place?.id ?? host) }
                    }
            }
            if let card {
                BackgroundSegment(icon: .terminal, counts: card.counts, spoken: card.spoken(), open: processesOpen) { processesOpen.toggle() }
                    .transition(segmentTransition)
                    .popover(isPresented: $processesOpen, arrowEdge: .bottom) {
                        ProcessesListPopover(
                            card: card,
                            stopAll: { shell.perform(.conversation(.stopProcesses)) },
                            stopOne: { id in shell.perform(.conversation(.stopTask(id))) },
                            clear: { shell.perform(.conversation(.clearProcesses)) }
                        )
                    }
            }
            if let subagent, subagent.canStop { SubagentStopSegment { shell.perform(.conversation(.stopSubagent)) } }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: counts.isVisible)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: card == nil)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: runs.isVisible)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: created.isVisible)
        .glassSurface(in: .capsule)
        .overlay { if counts.isRunning || card?.counts.isRunning == true || runs.counts.isRunning || created.counts.isRunning || subagent?.state == .running { RunningGlow(moves: moves) } }
        .onChange(of: shell.selection) { closeLists() }
        .onChange(of: shell.subagents) { closeLists() }
        .onChange(of: counts.isVisible) { _, visible in if visible == false { subagentsOpen = false } }
        .onChange(of: card == nil) { _, gone in if gone { processesOpen = false } }
        .onChange(of: runs.isVisible) { _, visible in if visible == false { runsOpen = false } }
        .onChange(of: created.isVisible) { _, visible in if visible == false { createdOpen = false } }
    }
}

extension SessionHeaderCluster {
    /// How a segment comes in when the first subagent or process shows up (and goes when the last is cleared): it grows from its centre as it fades in; Reduce Motion only fades.
    fileprivate var segmentTransition: AnyTransition {
        reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity)
    }

    /// How the whole capsule comes into the header the first time something shows for the view.
    static func entrance(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .scale(scale: 0.8, anchor: .trailing).combined(with: .opacity)
    }

    fileprivate func closeLists() {
        subagentsOpen = false
        processesOpen = false
        runsOpen = false
        createdOpen = false
    }

    /// A row of the Provider runs or Sessions list opens that session in the window.
    fileprivate func open(_ id: String, host: String) {
        closeLists()
        shell.openHandedOver(id, host: host)
    }
}

/// The arc that turns round the capsule while a launch runs; it stands still with Reduce Motion unless `moves` says otherwise.
private struct RunningGlow: View {
    let moves: Bool?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GlowEdge(color: .thought, waiting: false, moves: moves ?? (reduceMotion == false), cornerRadius: HeaderMetrics.itemHeight / 2)
            .allowsHitTesting(false)
    }
}
