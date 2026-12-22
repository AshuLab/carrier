import AppKit
import SwiftUI

/// One line of a menu the app draws with AppKit: a button with `action`, or a submenu of `children`. The sessions' and the terminals' menus both become
/// these, so the menus that show icons are drawn alike: AppKit's own `NSMenu`, whose icons the system draws in the text's colour.
struct NativeMenuItem {
    enum Image {
        /// An SF Symbol.
        case symbol(String)
        /// A dot that keeps its own colour (a template's).
        case dot(NSColor)
        /// An image drawn by the caller: an account's or a host's mark.
        case picture(NSImage)
    }

    let title: String
    var image: Image?
    var action: (() -> Void)?
    var children: [NativeMenuItem] = []
    var destructive = false
    /// Why the item cannot be used now, in words for its tooltip; nil while it can.
    var disabledReason: String?
    /// Ticked: the choice that is on.
    var checked = false
    /// A count said after the title, in grey (the system's badge is a capsule of its own).
    var count: Int?
    /// The title of a section, not a line to press.
    var header = false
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
    if item.header { return NSMenuItem.sectionHeader(title: item.title) }
    let entry = NSMenuItem(title: item.title, action: nil, keyEquivalent: "")
    switch item.image {
    case .symbol(let name): showIcon(name, on: entry)
    case .dot(let color): showImage(dotImage(color), on: entry)
    case .picture(let image): showImage(image, on: entry)
    case nil: break
    }
    entry.state = item.checked ? .on : .off
    if let count = item.count { entry.attributedTitle = countedTitle(item.title, count) }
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

private func countedTitle(_ title: String, _ count: Int) -> NSAttributedString {
    let font = NSFont.menuFont(ofSize: 0)
    let text = NSMutableAttributedString(string: title, attributes: [.font: font])
    text.append(NSAttributedString(string: "  \(count)", attributes: [.font: font, .foregroundColor: NSColor.secondaryLabelColor]))
    return text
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
    /// `enabled` is false while the view holds a field being typed in, so a right click on it gets the text's own menu (Cut, Copy, Paste).
    func nativeContextMenu(enabled: Bool = true, _ sections: @escaping () -> [[NativeMenuItem]]) -> some View {
        overlay(RightClickMenu(enabled: enabled, menu: { nativeMenu(sections()) }))
    }
}

/// A button that opens a menu under itself, for the ⋯ and + of a row: the same menu as the right button's, not a SwiftUI `Menu` (which tints its icons).
/// It opens at the button and not at the pointer, so Space or Return on it (the keyboard, VoiceOver) opens it in place.
struct NativeMenuButton<Label: View>: View {
    let sections: () -> [[NativeMenuItem]]
    @ViewBuilder let label: Label

    var body: some View {
        NativeMenuAnchor(sections: sections) { open in Button(action: open) { label } }
    }
}

/// Hands `content` the action that opens `sections` as a menu under it: for a face that is already a button (`IconButton`, `ToolbarPillButton`).
struct NativeMenuAnchor<Content: View>: View {
    let sections: () -> [[NativeMenuItem]]
    @ViewBuilder let content: (_ open: @escaping () -> Void) -> Content
    @State private var anchor = MenuAnchor()

    var body: some View {
        content {
            guard let view = anchor.view else { return }
            nativeMenu(sections()).popUp(positioning: nil, at: NSPoint(x: 0, y: view.bounds.height + 2), in: view)
        }
        .background(AnchorView(anchor: anchor))
    }
}

/// The view a menu opens under.
private final class MenuAnchor {
    weak var view: NSView?
}

private struct AnchorView: NSViewRepresentable {
    let anchor: MenuAnchor

    func makeNSView(context: Context) -> NSView {
        let view = Flipped()
        anchor.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { anchor.view = view }

    /// Its y grows downward, so the bottom edge is `bounds.height`.
    private final class Flipped: NSView {
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

/// Covers the row for the right button only (and control-click): any other click goes through to what is under it.
private struct RightClickMenu: NSViewRepresentable {
    let enabled: Bool
    let menu: () -> NSMenu

    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: Context) {
        view.makeMenu = menu
        view.enabled = enabled
    }

    final class Catcher: NSView {
        var makeMenu: () -> NSMenu = { NSMenu() }
        var enabled = true

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard enabled, let event = NSApp.currentEvent else { return nil }
            let secondary = event.type == .rightMouseDown || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
            return secondary ? super.hitTest(point) : nil
        }

        override func menu(for event: NSEvent) -> NSMenu? { makeMenu() }
    }
}

/// The symbol beside a menu item, in `color` when it has one. macOS 27 hides menu item images unless each item asks to show its own.
func showIcon(_ symbol: String, on item: NSMenuItem, color: NSColor? = nil) {
    let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
    showImage(color.map { image?.withSymbolConfiguration(.init(paletteColors: [$0])) } ?? image, on: item)
}

/// An image beside a menu item, asking macOS 27 to show it.
func showImage(_ image: NSImage?, on item: NSMenuItem) {
    item.image = image
    // `preferredImageVisibility` (.visible is 1) is in the macOS 27 SDK only, and the release is built with Xcode 26.6: set it by key, so the
    // app built with either SDK keeps its icons on macOS 27, and an older macOS, which has no such property, is left alone.
    if item.responds(to: NSSelectorFromString("setPreferredImageVisibility:")) { item.setValue(1, forKey: "preferredImageVisibility") }
}
