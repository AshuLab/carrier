#if os(macOS) // macOS only: the Mac's side of the theme, `NSColor` and `NSFont` (the iPhone's is the `+iOS` file)
import AppKit
import CarrierCore
import SwiftUI

/// The Mac's side of `AppTheme`: what it asks the system, and what keeps it told.
extension AppTheme {
    static var systemIsDark: Bool { NSApplication.shared.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }

    static var systemReducesTransparency: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency }

    /// Calls `refresh` when the Mac changes how it looks (Reduce transparency, light and dark while the color scheme is System); the result keeps the observation alive.
    static func observeSystem(_ refresh: @escaping () -> Void) -> Any? {
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { _ in refresh() }
        return NSApplication.shared.observe(\.effectiveAppearance) { _, _ in DispatchQueue.main.async { refresh() } }
    }
}

extension NSColor {
    /// The dark pill of a call in the menu bar, the same in a light and a dark one.
    public static let callPill = NSColor(white: 0.11, alpha: 1)
}

extension Color {
    /// A semantic color of `design/tokens.json`: its light or its dark version, whichever the appearance in force is.
    public init(_ pair: SchemePair<UInt32>) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let color = RGBA(hex: appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? pair.dark : pair.light)
            return NSColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: color.alpha)
        })
    }

    /// The system's color of a window.
    static var systemWindow: Color { Color(nsColor: .windowBackgroundColor) }

    /// The system's ring around the field that has the keyboard.
    static var systemFocusRing: Color { Color(nsColor: .keyboardFocusIndicatorColor) }
}
#endif
