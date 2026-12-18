@testable import CarrierCore
import AppKit
import CarrierUI
import SwiftUI
import Testing
@testable import Carrier

private func subagents(_ end: String?) -> SubagentsList {
    var events = [
        ChatEvent(id: 1, at: 1_000, kind: "tool_start", callId: "a1", tool: "Agent"),
        ChatEvent(id: 2, at: 1_100, kind: "task", text: "Find the adapter", callId: "a1", taskId: "t-a1", state: "started", agentType: "general-purpose"),
    ]
    if let end { events.append(ChatEvent(id: 3, at: 61_000, kind: "task", callId: "a1", taskId: "t-a1", state: end, tools: 12, ms: 60_000)) }
    return subagentsList(in: events)
}

private let process = BackgroundTask(id: "p1", kind: "local_bash", description: "pnpm dev", agentWork: false)

@MainActor private func processesOnly() -> WindowShell {
    let shell = WindowShell()
    shell.processes = ProcessesCard([process])
    return shell
}

/// What the header's capsule draws for a session whose subagents end as `end` (nil: still running) and that has a background process or not.
@MainActor private func shell(_ end: String?, processes: Bool = false) -> WindowShell {
    let shell = WindowShell()
    shell.subagentsList = subagents(end)
    shell.processes = processes ? ProcessesCard([process]) : nil
    return shell
}

/// Drawn by a hosting view in an offscreen window: `ImageRenderer` draws nothing for a glass button when no window has drawn glass yet in the process,
/// so the test passed or not by the order the others ran in.
@MainActor private func render(_ shell: WindowShell, dark: Bool = false) throws -> (size: CGSize, bytes: [UInt8]) {
    let view = SessionHeaderCluster(shell: shell, moves: false)
        .environment(\.colorScheme, dark ? .dark : .light)
    let host = NSHostingView(rootView: view)
    let size = host.fittingSize
    host.frame = NSRect(origin: .zero, size: size)
    let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: rep)
    let image = try #require(rep.cgImage)
    let data = try #require(image.dataProvider?.data)
    let length = CFDataGetLength(data)
    var bytes = [UInt8](repeating: 0, count: length)
    CFDataGetBytes(data, CFRange(location: 0, length: length), &bytes)
    return (CGSize(width: size.width.rounded(), height: size.height.rounded()), bytes)
}

@MainActor @Test func theHeaderCapsuleMatchesToolbarButtonHeightAndDistinguishesEachStateWithoutColourAlone() throws {
    let expectedHeight = ToolbarPillButton.toolbarHeight
    for dark in [false, true] {
        let running = try render(shell(nil), dark: dark)
        let quietClean = try render(shell("completed"), dark: dark)
        let quietFailed = try render(shell("failed"), dark: dark)

        #expect(running.size.height == expectedHeight)
        #expect(quietClean.size.height == expectedHeight)
        #expect(quietFailed.size.height == expectedHeight)
        // the arc on running and the dot on failed each change the rendered pixels independently of colour
        #expect(running.bytes != quietClean.bytes)
        #expect(quietFailed.bytes != quietClean.bytes)
    }
}

private func ended(_ id: String, _ state: String) -> EndedProcess {
    EndedProcess(ChatEvent(id: 1, at: 1_000, kind: "process", text: "swift build", taskId: id, state: state, ms: 4_000, taskType: "local_bash"))!
}

@MainActor private func segment(_ counts: BackgroundCounts, dark: Bool = false) throws -> (size: CGSize, bytes: [UInt8]) {
    let view = SeparatedButtons { BackgroundSegment(icon: .robot, counts: counts, spoken: "x", action: {}) }
        .glassSurface(in: .capsule)
        .environment(\.colorScheme, dark ? .dark : .light)
    let host = NSHostingView(rootView: view)
    let size = host.fittingSize
    host.frame = NSRect(origin: .zero, size: size)
    let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: rep)
    let image = try #require(rep.cgImage)
    let data = try #require(image.dataProvider?.data)
    var bytes = [UInt8](repeating: 0, count: CFDataGetLength(data))
    CFDataGetBytes(data, CFRange(location: 0, length: bytes.count), &bytes)
    return (CGSize(width: size.width.rounded(), height: size.height.rounded()), bytes)
}

// A segment stays while it has finished ones: the capsule is there for a session whose subagents all ended, or whose only process ended, until Clear.
@MainActor @Test func theCapsuleStaysWhileSomethingFinishedAndIsLeftOutWhenTheLastIsCleared() {
    let shell = WindowShell()
    shell.processes = ProcessesCard([], ended: [ended("e1", "failed")])
    #expect(SessionHeaderCluster.shows(shell))
    shell.processes = ProcessesCard([], ended: [ended("e1", "failed")], cleared: ["e1"])
    #expect(shell.processes == nil && SessionHeaderCluster.shows(shell) == false)
    // a subagent view always has its state, and with it the two segments of what that subagent launched
    #expect(SessionHeaderCluster.shows(shell, subagent: SubagentHeader(title: "T", type: "Explore", state: .completed, startedAt: 0, durationMs: 1)))
}

// With the subagent view's state, its two segments and Stop, the capsule is one capsule of the toolbar's height.
@MainActor @Test func theSubagentViewsCapsuleHasTheStateTheTwoSegmentsAndStopInOneHeight() throws {
    let shell = shell(nil, processes: true)
    let running = SubagentHeader(title: "T", type: "Explore", state: .running, startedAt: 0, durationMs: nil, taskId: "t1")
    let alone = SessionHeaderCluster(shell: shell, subagent: SubagentHeader(title: "T", type: "Explore", state: .completed, startedAt: 0, durationMs: 1), moves: false)
    let withStop = SessionHeaderCluster(shell: shell, subagent: running, moves: false)
    for view in [AnyView(alone), AnyView(withStop)] {
        let host = NSHostingView(rootView: view)
        #expect(host.fittingSize.height == ToolbarPillButton.toolbarHeight)
    }
    #expect(NSHostingView(rootView: withStop).fittingSize.width > NSHostingView(rootView: alone).fittingSize.width)
}

@MainActor private func popover(_ card: ProcessesCard) -> ProcessesListPopover { ProcessesListPopover(card: card, clock: Date(timeIntervalSince1970: 100), stopAll: {}, stopOne: { _ in }, clear: {}) }

@MainActor private func height(_ view: some View) throws -> Int {
    let renderer = ImageRenderer(content: view.environment(\.windowSize, CGSize(width: 1100, height: 700)))
    renderer.scale = 2
    return try #require(renderer.cgImage).height
}

// The Processes list: a Running section and an Ended one, each with its line; the list is taller with both, and capped by the window.
@MainActor @Test func theProcessesListHasARunningSectionAndAnEndedOne() throws {
    let running = ProcessesCard([process])!
    let endedOnly = ProcessesCard([], ended: [ended("e1", "completed")])!
    let both = ProcessesCard([process], ended: [ended("e1", "completed"), ended("e2", "failed"), ended("e3", "stopped")])!
    let hRunning = try height(popover(running))
    let hEnded = try height(popover(endedOnly))
    let hBoth = try height(popover(both))
    #expect(hRunning > 0 && hEnded > hRunning)
    #expect(hBoth > hEnded)
    let many = ProcessesCard([], ended: (1...30).map { ended("e\($0)", "completed") })!
    #expect(try height(popover(many)) <= 400 * 2)
}


private func handed(_ id: String, _ state: DelegationState) -> HandedOver { HandedOver(id: id, agent: "codex", title: "Task \(id)", state: state) }

// The Provider runs and Sessions lists: a Running section and a Finished one, each row a line; taller with both, capped by the window.
@MainActor @Test func theHandedOverListHasARunningSectionAndAFinishedOneAndIsCappedByTheWindow() throws {
    func list(_ items: [HandedOver]) -> HandedOverListPopover {
        HandedOverListPopover(list: HandedOverList(items: items), spoken: "Sessions", opens: "Opens the session", host: ServerChoice.thisMacID) { _ in }
    }
    let running = try height(list([handed("a", .working)]))
    let finished = try height(list([handed("a", .done)]))
    let both = try height(list([handed("a", .working), handed("b", .needsYou), handed("c", .failed), handed("d", .done)]))
    #expect(running > 0 && finished == running && both > running)
    #expect(try height(list((1...30).map { handed("\($0)", .done) })) <= 400 * 2)
}

private func listedRecord(_ id: String, _ state: String, created by: String? = nil, children: String = "[]") throws -> SessionRecord {
    try JSONDecoder().decode(SessionRecord.self, from: Data(#"{"id": "\#(id)", "agent": "claude", "harness": "claude", "folder": "/w", "state": "\#(state)", "createdAt": 1, "lastActiveAt": 1, "archived": false, "live": true, "createdBySessionId": \#(by.map { "\"\($0)\"" } ?? "null"), "children": \#(children)}"#.utf8))
}

// The capsule is there for a chat while one of what it handed over runs, over the conversation only, and goes when all finished.
@MainActor @Test func theCapsuleIsThereForAChatWhileOneOfWhatItHandedOverRunsAndOnlyOverItsConversation() throws {
    let shell = WindowShell()
    shell.selection = .session(SessionKey(host: "h", id: "me"))
    func shows(_ records: [SessionRecord], subagent: SubagentHeader? = nil) -> Bool { SessionHeaderCluster.shows(shell, subagent: subagent, handed: SessionHeaderCluster.handedOver(shell) { _ in records }?.lists) }
    let run = #"[{"id": "r1", "agent": "codex", "harness": "codex", "state": "working", "level": 1, "needsPerson": false}]"#
    let ended = #"[{"id": "r1", "agent": "codex", "harness": "codex", "state": "idle", "level": 1, "needsPerson": false, "lastOutcome": "ok"}]"#
    #expect(shows([try listedRecord("me", "idle")]) == false)
    #expect(shows([try listedRecord("me", "idle", children: run)]))
    #expect(shows([try listedRecord("me", "idle"), try listedRecord("s1", "waiting_approval", created: "me")]))
    #expect(shows([try listedRecord("me", "idle", children: ended), try listedRecord("s1", "idle", created: "me")]) == false)
    #expect(SessionHeaderCluster.handedOver(shell) { _ in [try! listedRecord("me", "idle", children: run)] }?.host == "h")
    // a subagent's view counts only what that subagent launched, and another page has none
    shell.subagents = ["call-1"]
    #expect(SessionHeaderCluster.handedOver(shell) { _ in [try! listedRecord("me", "idle", children: run)] } == nil)
    shell.subagents = []
    shell.selection = .newSession
    #expect(shows([try listedRecord("me", "idle", children: run)]) == false)
}

// The lists are kept for one read of the host's sessions: the same read answers from the cache, a newer one (the host's sessions changed) or another session makes them again.
@MainActor @Test func theHandedOverListsAreKeptForOneReadAndMadeAgainWhenTheHostsSessionsChange() throws {
    let run = #"[{"id": "r1", "agent": "codex", "harness": "codex", "state": "working", "level": 1, "needsPerson": false}]"#
    let before = Date(timeIntervalSince1970: 100)
    let key = SessionHeaderCluster.HandedKey(session: "me", host: "h", read: before)
    var made = 0
    func lists(_ key: SessionHeaderCluster.HandedKey, _ records: [SessionRecord]) -> HandedOverLists {
        SessionHeaderCluster.handedLists(key) { made += 1; return HandedOverLists(of: key.session, in: records) }
    }
    let first = lists(key, [try listedRecord("me", "idle")])
    #expect(first.runs.isVisible == false)
    // the same read: the lists kept, whatever it is asked to make
    #expect(lists(key, [try listedRecord("me", "idle", children: run)]) == first && made == 1)
    // a later read of the host's sessions, or another session: fresh lists
    let later = SessionHeaderCluster.HandedKey(session: "me", host: "h", read: before.addingTimeInterval(1))
    #expect(lists(later, [try listedRecord("me", "idle", children: run)]).runs.isVisible && made == 2)
    #expect(lists(SessionHeaderCluster.HandedKey(session: "other", host: "h", read: later.read), [try listedRecord("other", "idle")]).runs.isVisible == false && made == 3)
}
