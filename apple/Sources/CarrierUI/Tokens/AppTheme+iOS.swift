#if os(iOS)
import CarrierCore
import SwiftUI
import UIKit

/// The iPhone's side of `AppTheme`: what it asks the system, and what keeps it told.
extension AppTheme {
    static var systemIsDark: Bool {
        let scene = UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.first
        return (scene?.traitCollection ?? .current).userInterfaceStyle == .dark
    }

    static var systemReducesTransparency: Bool { UIAccessibility.isReduceTransparencyEnabled }

    /// Calls `refresh` when the system changes how it looks. shortcut: light and dark is read again when the app becomes active, not the moment it flips; upgrade with a trait registration on the window when a screen shows the System scheme live.
    static func observeSystem(_ refresh: @escaping () -> Void) -> Any? {
        let names = [UIAccessibility.reduceTransparencyStatusDidChangeNotification, UIApplication.didBecomeActiveNotification]
        return names.map { NotificationCenter.default.addObserver(forName: $0, object: nil, queue: .main) { _ in refresh() } }
    }
}

extension Color {
    /// A semantic color of `design/tokens.json`: its light or its dark version, whichever the appearance in force is.
    public init(_ pair: SchemePair<UInt32>) {
        self.init(uiColor: UIColor { traits in
            let color = RGBA(hex: traits.userInterfaceStyle == .dark ? pair.dark : pair.light)
            return UIColor(red: color.red, green: color.green, blue: color.blue, alpha: color.alpha)
        })
    }

    /// The system's color of a window.
    static var systemWindow: Color { Color(uiColor: .systemBackground) }

    /// The system's ring around the field that has the keyboard: the phone has none of its own, so the tint.
    static var systemFocusRing: Color { Color.accentColor }
}
#endif
