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
    shell.processes = ProcessesCard([process], canStop: true)
    return shell
}

/// What the header's capsule draws for a session whose subagents end as `end` (nil: still running) and that has a background process or not.
@MainActor private func shell(_ end: String?, processes: Bool = false) -> WindowShell {
    let shell = WindowShell()
    shell.subagentsList = subagents(end)
    shell.processes = processes ? ProcessesCard([process], canStop: true) : nil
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

// The Subagents and Processes buttons share one capsule as tall as either: it is wider than the Subagents button alone and the Processes button alone, and not
// the sum of two capsules with a gap between them.
@MainActor @Test func theSubagentsAndProcessesButtonsShareOneCapsule() throws {
    let subagentsOnly = try render(shell("completed")).size
    let both = try render(shell("completed", processes: true)).size
    let processesOnly = try render(processesOnly()).size

    #expect(both.height == ToolbarPillButton.toolbarHeight)
    #expect(processesOnly.height == ToolbarPillButton.toolbarHeight)
    #expect(both.width > subagentsOnly.width)
    #expect(both.width > processesOnly.width)
    // the two segments and the hairline between them, with no gap
    #expect(both.width <= subagentsOnly.width + processesOnly.width + 1)
}

// The capsule is there for what the session has: nothing with no subagent and no process.
@MainActor @Test func theHeaderCapsuleIsLeftOutWithNothingToCount() {
    let none = WindowShell()
    #expect(SessionHeaderCluster.shows(none) == false)
    #expect(SessionHeaderCluster.shows(shell("completed")))
    #expect(SessionHeaderCluster.shows(processesOnly()))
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

// A segment with something running has its icon in the accent and no background of its own; with nothing running it is grey; the finished count is a check and a number
// beside it, so a segment that finished things is wider than one that has none, and the red mark is what a failure adds.
@MainActor @Test func aSegmentHasTheAccentIconWhileSomethingRunsAndQuietWhenNothingDoesAndShowsHowManyFinished() throws {
    for dark in [false, true] {
        let running = try segment(BackgroundCounts(running: 1, finished: 0), dark: dark)
        let runningWithDone = try segment(BackgroundCounts(running: 1, finished: 3), dark: dark)
        let quietWithDone = try segment(BackgroundCounts(running: 0, finished: 3), dark: dark)
        let quietFailed = try segment(BackgroundCounts(running: 0, finished: 3, failed: 1), dark: dark)
        #expect(running.size.height == ToolbarPillButton.toolbarHeight)
        #expect(runningWithDone.size.width > running.size.width)
        #expect(runningWithDone.size.width == quietWithDone.size.width)
        #expect(runningWithDone.bytes != quietWithDone.bytes)
        #expect(quietFailed.bytes != quietWithDone.bytes && quietFailed.size.width > quietWithDone.size.width)
    }
}

// The capsule's arc turns only while a subagent runs: with the subagents quiet the capsule is drawn without it, and a running process alone has none.
@MainActor @Test func theArcStopsWhenNoSubagentRunsAndAProcessAloneNeverMovesIt() throws {
    for dark in [false, true] {
        let running = try render(shell(nil), dark: dark)
        let quiet = try render(shell("completed"), dark: dark)
        #expect(running.bytes != quiet.bytes)
        let processRunning = try render(processesOnly(), dark: dark)
        let processEnded = WindowShell()
        processEnded.processes = ProcessesCard([], ended: [ended("e1", "completed")], canStop: true)
        let processQuiet = try render(processEnded, dark: dark)
        // a running process has its icon in the accent, but the capsule's edge is the same: the glow is the subagents'
        #expect(processRunning.size.height == processQuiet.size.height)
        #expect(processRunning.bytes != processQuiet.bytes)
    }
}

// A segment stays while it has finished ones: the capsule is there for a session whose subagents all ended, or whose only process ended, until Clear.
@MainActor @Test func theCapsuleStaysWhileSomethingFinishedAndIsLeftOutWhenTheLastIsCleared() {
    let shell = WindowShell()
    shell.processes = ProcessesCard([], ended: [ended("e1", "failed")], canStop: true)
    #expect(SessionHeaderCluster.shows(shell))
    shell.processes = ProcessesCard([], ended: [ended("e1", "failed")], cleared: ["e1"], canStop: true)
    #expect(shell.processes == nil && SessionHeaderCluster.shows(shell) == false)
    // a subagent view always has its state, and with it the two segments of what that subagent launched
    #expect(SessionHeaderCluster.shows(shell, subagent: SubagentHeader(title: "T", type: "Explore", state: .completed, startedAt: 0, durationMs: 1)))
}

// With the subagent view's state, its two segments and Stop, the capsule is one capsule of the toolbar's height.
@MainActor @Test func theSubagentViewsCapsuleHasTheStateTheTwoSegmentsAndStopInOneHeight() throws {
    let shell = shell(nil, processes: true)
    let running = SubagentHeader(title: "T", type: "Explore", state: .running, startedAt: 0, durationMs: nil, taskId: "t1", hostStops: true)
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
    let running = ProcessesCard([process], canStop: true)!
    let endedOnly = ProcessesCard([], ended: [ended("e1", "completed")], canStop: true)!
    let both = ProcessesCard([process], ended: [ended("e1", "completed"), ended("e2", "failed"), ended("e3", "stopped")], canStop: true)!
    let hRunning = try height(popover(running))
    let hEnded = try height(popover(endedOnly))
    let hBoth = try height(popover(both))
    #expect(hRunning > 0 && hEnded > hRunning)
    #expect(hBoth > hEnded)
    let many = ProcessesCard([], ended: (1...30).map { ended("e\($0)", "completed") }, canStop: true)!
    #expect(try height(popover(many)) <= 400 * 2)
    // a host that cannot stop: the rows have no Stop and the list is as high
    let noStop = ProcessesCard([process, process], canStop: false)!
    #expect(try height(popover(noStop)) == (try height(popover(ProcessesCard([process, process], canStop: true)!))))
}

// An ended process row draws how it ended with a different mark and word for each outcome, and how long ago it ended from the clock.
@MainActor @Test func anEndedProcessRowTellsEachOutcomeApartAndAgesWithTheClock() throws {
    func row(_ state: String, now: TimeInterval = 100) throws -> [UInt8] {
        let renderer = ImageRenderer(content: EndedProcessRow(process: ended("e", state), clock: Date(timeIntervalSince1970: now)).frame(width: ProcessesListPopover.width))
        renderer.scale = 2
        let picture = try #require(renderer.cgImage)
        let data = try #require(picture.dataProvider?.data)
        var bytes = [UInt8](repeating: 0, count: CFDataGetLength(data))
        CFDataGetBytes(data, CFRange(location: 0, length: bytes.count), &bytes)
        return bytes
    }
    let completed = try row("completed"), failed = try row("failed"), stopped = try row("stopped")
    #expect(completed != failed && failed != stopped && completed != stopped)
    #expect(try row("completed", now: 100) != row("completed", now: 400))
}
