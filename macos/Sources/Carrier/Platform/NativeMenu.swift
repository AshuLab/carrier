import AppKit
import SwiftUI

/// One line of a menu the app draws with AppKit: a button with `action`, or a submenu of `children`. The sessions' and the terminals' menus both become
/// these, so every context menu of the app is drawn alike: AppKit's own `NSMenu`, whose icons the system draws in the text's colour.
struct NativeMenuItem {
    enum Image {
        /// An SF Symbol.
        case symbol(String)
        /// A dot that keeps its own colour (a template's).
        case dot(NSColor)
    }

    let title: String
    let image: Image
    var action: (() -> Void)?
    var children: [NativeMenuItem] = []
    var destructive = false
    /// Why the item cannot be used now, in words for its tooltip; nil while it can.
    var disabledReason: String?
}

/// The sections as an `NSMenu`, a divider between sections. An item the menu cannot use stays off: with auto-enabling, the target it has would turn it on.
@MainActor func nativeMenu(_ sections: [[NativeMenuItem]]) -> NSMenu {
    let menu = NSMenu()
    menu.allowsContextMenuPlugIns = false
    menu.autoenablesItems = false
    for (index, section) in sections.enumerated() {
        if index > 0 { menu.addItem(.separator()) }
        for item in section { menu.addItem(nativeMenuEntry(item)) }
    }
    return menu
}

@MainActor private func nativeMenuEntry(_ item: NativeMenuItem) -> NSMenuItem {
    let entry = NSMenuItem(title: item.title, action: nil, keyEquivalent: "")
    switch item.image {
    case .symbol(let name): showIcon(name, on: entry)
    case .dot(let color): showImage(dotImage(color), on: entry)
    }
    if item.destructive { entry.attributedTitle = NSAttributedString(string: item.title, attributes: [.foregroundColor: NSColor.systemRed]) }
    if item.children.isEmpty {
        if let action = item.action {
            let handler = MenuHandler(action)
            entry.target = handler
            entry.action = #selector(MenuHandler.fire)
            entry.representedObject = handler  // the item does not keep its target alive
        } else {
            entry.isEnabled = false
        }
    } else {
        entry.submenu = nativeMenu([item.children])
    }
    if let reason = item.disabledReason {
        entry.isEnabled = false
        entry.toolTip = reason
    }
    return entry
}

private func dotImage(_ color: NSColor) -> NSImage {
    let image = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { rect in
        color.setFill()
        NSBezierPath(ovalIn: rect).fill()
        return true
    }
    image.isTemplate = false
    return image
}

private final class MenuHandler: NSObject {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
    @objc func fire() { run() }
}

extension View {
    /// The context menu of the view, an AppKit menu built once when the right button goes down: SwiftUI's rebuilds an open menu whenever what is behind it changes
    /// (a submenu flickered), tints the icons with the accent and has "Ask Siri" added on top. `sections` is called then, so it reads what is current.
    func nativeContextMenu(_ sections: @escaping () -> [[NativeMenuItem]]) -> some View {
        overlay(RightClickMenu(menu: { nativeMenu(sections()) }))
    }
}

/// A button that opens a menu under the pointer, for the ⋯ and + of a row: the same menu as the right button's, not a SwiftUI `Menu` (which tints its icons).
struct NativeMenuButton<Label: View>: View {
    let sections: () -> [[NativeMenuItem]]
    @ViewBuilder let label: Label

    var body: some View {
        Button {
            nativeMenu(sections()).popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        } label: { label }
    }
}

/// Covers the row for the right button only (and control-click): any other click goes through to what is under it.
private struct RightClickMenu: NSViewRepresentable {
    let menu: () -> NSMenu

    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: Context) { view.makeMenu = menu }

    final class Catcher: NSView {
        var makeMenu: () -> NSMenu = { NSMenu() }

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let event = NSApp.currentEvent else { return nil }
            let secondary = event.type == .rightMouseDown || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
            return secondary ? super.hitTest(point) : nil
        }

        override func menu(for event: NSEvent) -> NSMenu? { makeMenu() }
    }
}
