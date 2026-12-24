import CarrierCore
import Observation
import SwiftUI

/// The theme in force, for the views to read while they draw (as `TextSize` does): the theme, the accent, the tint and the translucent
/// windows of Settings, the color scheme that is showing and the system's Reduce transparency, all turned into `themeSurfaces`.
@Observable public final class AppTheme {
    public static let shared = AppTheme()

    private(set) var surfaces = AppTheme.current()
    /// What keeps the platform's observation of the system alive (its side is `AppTheme+macOS.swift` and `AppTheme+iOS.swift`).
    @ObservationIgnored private var systemObservation: Any?

    private init() {
        let refresh = { [self] in self.refresh() }
        // any change of the defaults: what Settings writes, and what Reset removes
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in refresh() }
        systemObservation = Self.observeSystem(refresh)
    }

    /// Makes the surfaces again from what the preferences and the system say now.
    func refresh() {
        let now = Self.current()
        if now != surfaces { surfaces = now }
    }

    private static func current() -> ThemeSurfaces {
        let preferences = AppPreferences()
        let dark = switch preferences.colorScheme {
        case .light: false
        case .dark: true
        case .system: Self.systemIsDark
        }
        #if os(iOS)
        return phoneThemeSurfaces(preferences.theme, scheme: dark ? .dark : .light, accent: preferences.accent)
        #else
        return themeSurfaces(
            preferences.theme, scheme: dark ? .dark : .light, accent: preferences.accent, tint: preferences.tint,
            translucent: preferences.translucent(systemReducesTransparency: Self.systemReducesTransparency)
        )
        #endif
    }

    /// The accent of the app's own views: the theme's, or the Mac's while the theme has none.
    public var accent: Color { surfaces.accent.map(Color.init) ?? .accentColor }
}

extension Color {
    public init(_ color: RGBA) { self.init(.sRGB, red: color.red, green: color.green, blue: color.blue, opacity: color.alpha) }

    /// A color by hue, saturation and brightness: the dictation's, derived from the accent the person picked.
    public init(_ hsb: HSB) { self.init(hue: hsb.hue, saturation: hsb.saturation, brightness: hsb.brightness) }

    /// The color of the window under a view that has to blend into it (the halo behind the message box's selects): the theme's, or the
    /// system's while the theme has none of its own (Carrier's translucent windows).
    public static var themeWindow: Color {
        let window = AppTheme.shared.surfaces.window
        return window.alpha > 0 ? Color(window) : Color.systemWindow
    }
}

#if os(iOS)
extension Color {
    /// The fill of a pill, a bubble or a block on the page: the theme's, or the system's while the theme is Carrier.
    public static var themeRaised: Color { AppTheme.shared.surfaces.card.map(Color.init) ?? Color(uiColor: .secondarySystemBackground) }

    /// The fill of a card on a grouped page.
    public static var themeCard: Color { AppTheme.shared.surfaces.card.map(Color.init) ?? Color(uiColor: .secondarySystemGroupedBackground) }

    /// The page under the cards of a grouped screen that is not a list.
    public static var themeGrouped: Color { AppTheme.shared.surfaces.card == nil ? Color(uiColor: .systemGroupedBackground) : themeWindow }
}
#endif

extension View {
    /// The rows of a list on the theme's card color; with Carrier, and on the Mac, the system's own.
    public func themedRows() -> some View { listRowBackground(AppTheme.shared.surfaces.card.map(Color.init)) }

    /// The theme's page under a list or a form; with Carrier, the system's own. The same view either way, so choosing a theme keeps the scroll.
    public func themedList() -> some View {
        let surfaces = AppTheme.shared.surfaces
        return scrollContentBackground(surfaces.card == nil ? .automatic : .hidden)
            .background { (surfaces.card == nil ? Color.clear : Color(surfaces.window)).ignoresSafeArea() }
    }
}

/// The system's grouped list on the theme's colors.
public struct ThemedList<Content: View>: View {
    @ViewBuilder var content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        List { Group { content }.themedRows() }.themedList()
    }
}

/// The disc behind the mark on the corner of an avatar (a role's, a session's): opaque, lighter than the dark windows and white in the light ones, with a
/// ring that shows over a picture too. The window's color is not it: that one is translucent in some themes and the mark, the account's own icon or
/// color, was lost against the picture.
private struct AvatarCornerDisc: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .background(Circle().fill(scheme == .dark ? Color(white: 0.22) : Color.white))
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.3), lineWidth: 1))
    }
}

/// `themed()` reads the theme in its own body, while the view draws, and not when it is applied: the Settings window is built once, and a color picked
/// after that has to reach its switches and sliders (the system's controls take the `tint`, not a static color).
private struct Themed: ViewModifier {
    func body(content: Content) -> some View {
        let surfaces = AppTheme.shared.surfaces
        content
            .modifier(PieceEnvironment())
            .tint(surfaces.accent.map(Color.init))
            .presentationBackground(surfaces.window.alpha > 0 ? AnyShapeStyle(Color(surfaces.window)) : AnyShapeStyle(.background))
    }
}

extension View {
    public func avatarCornerDisc() -> some View { modifier(AvatarCornerDisc()) }

    /// The theme's accent and window color, with the text size and the `PieceTheme` the pieces read, on the root of a window or a sheet. A sheet is another window: it takes neither the accent nor
    /// the color of the window it opens over. Carrier's translucent windows have no color of their own, so the sheet keeps the system's.
    public func themed() -> some View {
        #if os(iOS)
        return modifier(Themed()).modifier(FollowColorScheme())
        #else
        return modifier(Themed())
        #endif
    }

    /// The color the theme gives the windows, under the content and under the title bar, where a page would otherwise show the system's grey.
    public func themedWindowBackground() -> some View { background { Color(AppTheme.shared.surfaces.window).ignoresSafeArea() } }

    /// The color the theme gives the sidebar, under the content.
    public func themedSidebarBackground() -> some View { background(Color(AppTheme.shared.surfaces.sidebar)) }
}
