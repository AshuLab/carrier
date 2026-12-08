import AppKit
import CarrierCore
@testable import CarrierUI
import SwiftUI
import Testing
@testable import Carrier

@MainActor
struct TerminalWorkspaceLayoutTests {
    private func makeStore() -> (store: CarrierTerminalStore, cleanup: () -> Void) {
        let suite = "carrier.layout.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let store = CarrierTerminalStore(
            fileStore: TerminalWorkspaceFileStore(fileURL: nil),
            preferences: AppPreferences(defaults: defaults),
            scheme: .dark
        )
        return (store, {
            store.teardownAll()
            defaults.removePersistentDomain(forName: suite)
        })
    }

    @Test func singlePaneHostPlacesHeaderAboveTerminalSurface() async throws {
        let (store, cleanup) = makeStore()
        defer { cleanup() }

        let terminalId = store.createStandaloneTerminal(workingDirectory: "/tmp")
        let view = NavigationSplitView {
            Text("Sidebar")
        } detail: {
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    Group {
                        TerminalDetailView(
                            store: store,
                            terminalId: terminalId,
                            newTerminal: {}
                        )
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .themedWindowBackground()
        }
        .frame(width: 900, height: 600)

        let host = NSHostingController(rootView: view)
        host.sizingOptions = []
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.setContentSize(NSSize(width: 900, height: 600))
        window.makeKeyAndOrderFront(nil)
        host.view.layoutSubtreeIfNeeded()
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(200))
        host.view.layoutSubtreeIfNeeded()

        var entries: [String] = []
        var terminalFrame: NSRect?
        var detailColumnFrame: NSRect?
        func walk(_ v: NSView, depth: Int = 0) {
            let name = String(describing: type(of: v))
            let rect = v.convert(v.bounds, to: host.view)
            entries.append("\(String(repeating: " ", count: depth))\(name)=\(rect)")
            if name == "TerminalView" {
                terminalFrame = rect
            }
            if name.contains("ColumnView"), rect.width >= 400, detailColumnFrame == nil {
                detailColumnFrame = rect
            }
            for sub in v.subviews { walk(sub, depth: depth + 1) }
        }
        walk(host.view)

        let msg = "safe=\(host.view.safeAreaInsets) entries=\(entries.joined(separator: " | "))"
        let actual = try #require(terminalFrame, "Missing the terminal view: \(msg)")
        let column = try #require(detailColumnFrame, "Missing the detail column: \(msg)")
        // The detail view is a plain column under the window's header (which the page adds, not this view): the terminal is not above the top safe area, with the shared tab bar below it.
        let topInset = host.view.safeAreaInsets.top
        #expect(actual.minY >= topInset - 1, "Expected the terminal at or below the top safe area: \(msg)")
        // The terminal's card fills the page's column: the margin from the window's edge is the panel's, not this view's (the left one is the sidebar's, which this window lays over the column).
        // With Glass on (the default) the terminal sits `TerminalSurfaceCard.rim` in from the card's edge.
        #expect(abs(column.maxX - actual.maxX - TerminalSurfaceCard.rim) <= 1, "Expected the terminal to reach the column's right edge: \(msg)")
        // A shell has its command line under the screen (the input panel, whose height follows its text), so the screen ends at or above the gap and the tab bar under the card.
        #expect(column.maxY - actual.maxY >= TerminalTabBarView<EmptyView>.height + LayoutMetrics.gap - 1, "Expected the terminal screen to end at or above the tab bar: \(msg)")
        window.close()
    }

    @Test func splitPanesAreSeparateCardsOneGapApart() async throws {
        let (store, cleanup) = makeStore()
        defer { cleanup() }

        let terminalId = store.createStandaloneTerminal(workingDirectory: "/tmp")
        let tab = try #require(store.activeTab(for: .terminal(terminalId)))
        _ = store.splitPane(tab.activePaneId, edge: .trailing)

        let host = NSHostingController(rootView: TerminalDetailView(store: store, terminalId: terminalId, newTerminal: {}).frame(width: 900, height: 600))
        host.sizingOptions = []
        let window = NSWindow(contentViewController: host)
        window.setContentSize(NSSize(width: 900, height: 600))
        window.makeKeyAndOrderFront(nil)
        host.view.layoutSubtreeIfNeeded()
        try? await Task.sleep(for: .milliseconds(300))
        host.view.layoutSubtreeIfNeeded()

        var frames: [NSRect] = []
        func walk(_ v: NSView) {
            if String(describing: type(of: v)) == "TerminalView" { frames.append(v.convert(v.bounds, to: host.view)) }
            v.subviews.forEach(walk)
        }
        walk(host.view)
        let panes = frames.sorted { $0.minX < $1.minX }
        try #require(panes.count == 2, "Expected two panes: \(frames)")
        // the cards are one gap apart; with Glass on (the default) each terminal is `TerminalSurfaceCard.rim` in from its card's edge
        #expect(abs((panes[1].minX - panes[0].maxX) - (LayoutMetrics.gap + 2 * TerminalSurfaceCard.rim)) <= 1, "Expected one gap between the panes' cards: \(panes)")
        window.close()
    }

    @Test func sharedTabBarRendersCompactStripAtConfiguredHeight() throws {
        let (store, cleanup) = makeStore()
        defer { cleanup() }

        let owner = TerminalOwner.terminal(UUID())
        let first = store.openTab(for: owner, workingDirectory: "/tmp/one", title: "one")
        _ = store.openTab(for: owner, workingDirectory: "/tmp/two", title: "two")
        _ = store.splitPane(first.activePaneId, edge: .trailing)

        let renderer = ImageRenderer(
            content: TerminalTabBarView(
                store: store,
                tabs: store.tabs(for: owner),
                activeTabId: first.id,
                onSelectTab: { _ in },
                onAddTab: {},
                onCloseTab: { _ in },
                onCloseOtherTabs: { _ in }
            )
            .frame(width: 480)
        )
        renderer.scale = 2
        let cgImage = try #require(renderer.cgImage)
        #expect(cgImage.height == Int(TerminalTabBarView<EmptyView>.height) * 2)
    }

    @Test func hoverControlsCapsuleRendersAtToolbarPillHeightWithoutLeftTitle() throws {
        let pane = TerminalPane(
            id: UUID(),
            title: "dev-shell",
            workingDirectory: "/tmp/project"
        )
        let renderer = ImageRenderer(
            content: TerminalPaneHeaderView(
                pane: pane,
                isSplit: true,
                isZoomed: false,
                onBeginDrag: { NSItemProvider(object: pane.id.uuidString as NSString) },
                splitRight: {},
                splitDown: {},
                toggleZoom: {},
                equalizeSplits: {},
                moveToNewTab: {},
                close: {}
            )
            .fixedSize()
        )
        renderer.scale = 2
        let cgImage = try #require(renderer.cgImage)
        // 28 pt height at 2x scale = 56 px; compact grouped capsule width stays well under 240 pt (480 px).
        #expect(cgImage.height == Int(ToolbarPillButton.height) * 2)
        #expect(cgImage.width > 100 && cgImage.width < 480)
    }
}
