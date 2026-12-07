import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The one surface of the main window, drawn once behind everything (the sidebar, the header, the gaps between the cards and the cards themselves) and running under the header:
/// the theme's window color, solid (always painted, so the header over it is the same whether or not the window is the key one); with Translucent windows on, that color at
/// `WindowBackdrop.blurredAlpha` over a blur of the desktop (`BehindWindowBlur`), uniformly under everything; and over the solid color the picture chosen in
/// Settings > Appearance > Background, if any, which wins over the translucency. The picture is decoded and measured off the main thread (`BackgroundPicture`, once per
/// file) and is not drawn while the system's Reduce Transparency is on, which also makes the surface solid.
struct PanelBackground: View {
    @AppStorage(Preference.appearanceBackgroundImage) private var imageName
    @AppStorage(Preference.appearanceBackgroundBlur) private var blur
    @AppStorage(Preference.appearanceBackgroundVeil) private var veil
    @AppStorage(Preference.appearanceBackgroundSaturation) private var saturation
    @Environment(\.colorScheme) private var scheme
    @Environment(\.pieceTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.windowBackdrop) private var backdrop
    @Environment(WindowChrome.self) private var chrome
    @State private var picture: BackgroundPicture?

    var body: some View {
        Color(backdrop.paint)
            .background { if backdrop.blurs { BehindWindowBlur() } }
            .overlay {
                if let picture, reduceTransparency == false {
                    BackgroundImageLayer(
                        image: picture.image,
                        look: BackgroundLook(blur: blur, veil: veil, saturation: saturation, picture: picture, scheme: scheme, surfaces: theme.surfaces))
                }
            }
            .ignoresSafeArea()
            // the desktop can only show through a window that is not opaque
            .onChange(of: backdrop.blurs, initial: true) { chrome.showDesktop(backdrop.blurs) }
            .task(id: imageName) { picture = await BackgroundPicture.load(named: imageName, in: BackgroundImageStore(folder: currentCarrierFolder())) }
    }
}

/// The blur of what is behind the window (the desktop and the windows under it), the material the sidebar used to have: active also while the window is not the key one.
private struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .sidebar
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

extension EnvironmentValues {
    /// What the main window's surface is, for what rests on it and has to look like it (the sidebar's pinned row and the rows that fly to the Archive); set by `windowBackdrop()`.
    @Entry var windowBackdrop = WindowBackdrop.standard
}

/// Works out the main window's surface (`WindowBackdrop`) from what Settings says and puts it in the environment, in a view of its own so a change of theme, tint, Translucent
/// windows or picture redraws what reads it, and a resize does not.
private struct WindowBackdropReader: ViewModifier {
    @AppStorage(Preference.appearanceBackgroundImage) private var imageName
    @Environment(\.colorScheme) private var scheme
    /// Not read: it changes when Settings changes the theme, the tint or Translucent windows, which is when this has to be worked out again.
    @Environment(\.pieceTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let preferences = AppPreferences()
        let _ = theme
        let backdrop = windowBackdrop(
            preferences.theme, scheme: scheme == .dark ? .dark : .light, tint: preferences.tint,
            translucent: preferences.translucent(systemReducesTransparency: reduceTransparency), reduceTransparency: reduceTransparency, hasPicture: imageName != nil)
        content.environment(\.windowBackdrop, backdrop)
    }
}

extension View {
    /// Gives this view and what is under it the main window's surface to read.
    func windowBackdrop() -> some View { modifier(WindowBackdropReader()) }
}
