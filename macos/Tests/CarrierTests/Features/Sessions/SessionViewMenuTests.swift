import CarrierCore
import CarrierUI
import SwiftUI
import Testing
@testable import Carrier

// The one menu of sort and filter: what it lists, what is ticked and what a press changes.

@MainActor struct SessionViewMenuTests {
    private final class Box {
        var sort = SessionSort.status
        var filter = SessionFilter()
    }

    private let box = Box()

    private var menu: [[NativeMenuItem]] {
        let box = box
        let rows = ["claude", "claude", "codex"].enumerated().map { index, agent in
            SessionRow(id: "\(index)", title: "T", workspace: "w", agent: agent, state: .idle, updatedAt: Date(), archived: index == 1)
        }
        return sessionViewMenu(
            sort: Binding(get: { box.sort }, set: { box.sort = $0 }), filter: Binding(get: { box.filter }, set: { box.filter = $0 }),
            rows: rows, hosts: [], theme: .standard)
    }

    @Test func theSortInUseIsTickedAndAPressChangesIt() throws {
        #expect(menu[0].filter(\.checked).map(\.title) == [SessionSort.status.title])
        try #require(menu[0].first { $0.title == SessionSort.age.title }).action?()
        #expect(box.sort == .age)
    }

    @Test func anAgentCountsItsListedSessionsAndAPressTicksItOnAndOff() throws {
        let claude = try #require(menu[1].last?.children.first)
        #expect(claude.count == 1)
        claude.action?()
        #expect(box.filter.agents == ["claude"])
        #expect(menu[1].last?.count == 1)
        try #require(menu[1].last?.children.first).action?()
        #expect(box.filter.agents.isEmpty)
    }

    @Test func clearFiltersIsThereOnlyWhileSomethingIsOn() throws {
        #expect(menu.count == 2)
        box.filter.statuses = [.idle]
        try #require(menu.last?.first).action?()
        #expect(box.filter.count == 0)
    }

    @Test func aHiddenHostsSessionsAreNotCounted() throws {
        let hosts = ["a", "b"].map { HostLabel(id: $0, name: $0) }
        let rows = hosts.map { SessionRow(id: "1", host: $0.id, title: "T", workspace: "w", agent: "claude", state: .idle, updatedAt: Date()) }
        let menu = sessionViewMenu(sort: .constant(.status), filter: .constant(SessionFilter()), rows: rows, hosts: hosts, hidden: ["b"], theme: .standard)
        let agents = try #require(menu[1].first { $0.title == Copy.sessionsFilterAgent() })
        #expect(agents.children.first?.count == 1)
    }

    @Test func anAgentsMarkIsAShapeAndNotASquare() throws {
        let image = agentMenuImage("claude", host: ServerChoice.thisMacID)
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 28, pixelsHigh: 28, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: 28, height: 28))
        NSGraphicsContext.restoreGraphicsState()
        let alphas = (0..<28).flatMap { x in (0..<28).map { y in rep.colorAt(x: x, y: y)?.alphaComponent ?? 0 } }
        #expect(alphas.contains { $0 > 0.5 })
        #expect(rep.colorAt(x: 0, y: 0)?.alphaComponent == 0)
    }
}
