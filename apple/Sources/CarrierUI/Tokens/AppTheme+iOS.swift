#if os(iOS)
import CarrierCore
import SwiftUI
import UIKit

/// The iPhone's side of `AppTheme`: what it asks the system, and what keeps it told.
extension AppTheme {
    /// What the phone itself is set to, read from its screen: a window's own trait is the app's choice (Light or Dark in Settings) while it lasts, so reading it
    /// while going back to System would give the style that was just left.
    /// Read while a view draws or from an observer on the main queue, so always on the main actor; reading it from another thread is a bug.
    static var systemIsDark: Bool {
        MainActor.assumeIsolated {
            let scene = UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.first
            return (scene?.screen.traitCollection ?? .current).userInterfaceStyle == .dark
        }
    }

    static var systemReducesTransparency: Bool { MainActor.assumeIsolated { UIAccessibility.isReduceTransparencyEnabled } }

    /// Calls `refresh` when the system changes how it looks (Reduce transparency, the app coming back). The moment the phone flips while the app is open is `FollowColorScheme`'s.
    static func observeSystem(_ refresh: @escaping () -> Void) -> Any? {
        // the observers below run on the main queue, which is where `refresh` was made and is meant to run
        nonisolated(unsafe) let refresh = refresh
        let names = [UIAccessibility.reduceTransparencyStatusDidChangeNotification, UIApplication.didBecomeActiveNotification]
        return names.map { NotificationCenter.default.addObserver(forName: $0, object: nil, queue: .main) { _ in MainActor.assumeIsolated { refresh() } } }
    }
}

/// The color scheme chosen in Settings, on the iPhone: there is no `NSApp.appearance` to set for every window, so the root of each one asks for it, and the trait-resolved colors
/// (`Color(_ pair:)`) and `AppTheme.surfaces` agree on which of light and dark is showing. System asks for nothing: the phone's own.
struct FollowColorScheme: ViewModifier {
    @AppStorage(Preference.appearanceColorScheme) private var choice
    @Environment(\.colorScheme) private var shown

    func body(content: Content) -> some View {
        let scheme: ColorScheme? = switch choice {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
        // the theme's surfaces are made for one of light and dark: they are made again whenever the one that shows changes, which on System is the phone flipping
        return content.preferredColorScheme(scheme).onChange(of: shown) { AppTheme.shared.refresh() }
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
