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
    /// The sidebar's own surface while it is solid (Settings > Appearance > Layout > Sidebar); nil while it rests on the window's. Set by `windowBackdrop()`.
    @Entry var sidebarBackdrop: WindowBackdrop?
    /// How far the sidebar's content is from the column's left and bottom: the gap while the sidebar is a card. Set by `onSidebarSurface()`.
    @Entry var sidebarInset: CGFloat = 0
}

/// Works out the main window's surface (`WindowBackdrop`) from what Settings says and puts it in the environment, in a view of its own so a change of theme, tint, Translucent
/// windows or picture redraws what reads it, and a resize does not.
private struct WindowBackdropReader: ViewModifier {
    @AppStorage(Preference.appearanceBackgroundImage) private var imageName
    @AppStorage(Preference.appearanceSidebarSolid) private var sidebarSolid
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
        let sidebar = sidebarSolid ? solidSidebarBackdrop(preferences.theme, scheme: scheme == .dark ? .dark : .light, tint: preferences.tint) : nil
        content.environment(\.windowBackdrop, backdrop).environment(\.sidebarBackdrop, sidebar)
    }
}

/// What the sidebar rests on: nothing while it is see-through; while it is solid, its own opaque color, as a card like the detail's with Cards on (with its edge when Border is)
/// and as a full-height column with a line at the right with Cards off.
struct SidebarSurface: View {
    @AppStorage(Preference.appearanceCards) private var cards
    @AppStorage(Preference.appearanceCardBorder) private var cardBorder
    @Environment(\.sidebarBackdrop) private var backdrop
    private static let edge = 0.1

    var body: some View {
        let layout = LayoutMetrics(cards: cards, border: cardBorder)
        let shape = RoundedRectangle(cornerRadius: cards ? layout.radius : Tokens.Space.none, style: .continuous)
        shape.fill(Color(backdrop?.color ?? .clear))
            .overlay {
                if backdrop != nil {
                    if layout.bordered {
                        shape.strokeBorder(Color.primary.opacity(Self.edge), lineWidth: 1)
                    } else if cards == false {
                        Color.primary.opacity(Self.edge).frame(width: 1).frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
            // hidden, the surface is 0 wide and the line is not: without this half of it stays at the window's edge
            .clipped()
            // the gap at the right is the detail's
            .padding([.leading, .top, .bottom], cards ? layout.gap : Tokens.Space.none)
    }
}

/// What is in the sidebar and has to look like it (the pinned row, the rows that fly) reads `windowBackdrop`: here that is the sidebar's own while it has one.
/// On a card the content moves in by the card's gap, at the left and the bottom (the top row already leaves it, and the right has it from the rows).
private struct OnSidebarSurface: ViewModifier {
    @Environment(\.windowBackdrop) private var window
    @Environment(\.sidebarBackdrop) private var sidebar
    @AppStorage(Preference.appearanceCards) private var cards

    func body(content: Content) -> some View {
        let inset = sidebar != nil && cards ? LayoutMetrics.gap : Tokens.Space.none
        content
            .environment(\.sidebarInset, inset)
            .padding([.leading, .bottom], inset)
            .environment(\.windowBackdrop, sidebar ?? window)
    }
}

extension View {
    func onSidebarSurface() -> some View { modifier(OnSidebarSurface()) }

    /// Gives this view and what is under it the main window's surface to read.
    func windowBackdrop() -> some View { modifier(WindowBackdropReader()) }
}
