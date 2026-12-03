import AppKit
import Testing
@testable import Carrier

// The one menu builder of the app's context menus: what the sessions' and the terminals' menus become.

@MainActor struct NativeMenuTests {
    private func item(_ title: String, children: [NativeMenuItem] = [], destructive: Bool = false, reason: String? = nil, action: (() -> Void)? = nil) -> NativeMenuItem {
        NativeMenuItem(title: title, image: .symbol("folder"), action: action, children: children, destructive: destructive, disabledReason: reason)
    }

    @Test func aDividerSeparatesTheSections() {
        let menu = nativeMenu([[item("A") {}, item("B") {}], [item("C") {}]])
        #expect(menu.items.map(\.title) == ["A", "B", "", "C"])
        #expect(menu.items[2].isSeparatorItem)
    }

    @Test func anItemWithChildrenIsASubmenu() {
        let menu = nativeMenu([[item("Move", children: [item("One") {}, item("Two") {}])]])
        #expect(menu.items[0].submenu?.items.map(\.title) == ["One", "Two"])
    }

    @Test func anItemRunsItsActionOnce() throws {
        var runs = 0
        let entry = try #require(nativeMenu([[item("Go") { runs += 1 }]]).items.first)
        _ = entry.target?.perform(entry.action, with: entry)
        #expect(runs == 1)
    }

    @Test func anItemWithNoActionAndNoChildrenIsOff() throws {
        let entry = try #require(nativeMenu([[item("Nothing")]]).items.first)
        #expect(entry.isEnabled == false)
    }

    @Test func aReasonTurnsAnItemOffAndIsItsTooltip() throws {
        let entry = try #require(nativeMenu([[item("Archive", reason: "It works") {}]]).items.first)
        #expect(entry.isEnabled == false)
        #expect(entry.toolTip == "It works")
    }

    @Test func aDestructiveItemIsRed() throws {
        let entry = try #require(nativeMenu([[item("Delete…", destructive: true) {}]]).items.first)
        let color = entry.attributedTitle?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        #expect(color == NSColor.systemRed)
    }

    @Test func aDotKeepsItsOwnColour() throws {
        let entry = try #require(nativeMenu([[NativeMenuItem(title: "Template", image: .dot(.systemGreen), action: {})]]).items.first)
        #expect(entry.image?.isTemplate == false)
    }

    @Test func aSymbolIsDrawnByTheSystem() throws {
        let entry = try #require(nativeMenu([[item("Folder") {}]]).items.first)
        #expect(entry.image != nil)
    }
}
