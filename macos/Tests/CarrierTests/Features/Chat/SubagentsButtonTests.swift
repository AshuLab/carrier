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
