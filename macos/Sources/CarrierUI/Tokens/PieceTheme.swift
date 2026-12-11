import AppKit
import CarrierCore
import Observation
import SwiftUI

/// What a piece reads from the app beyond `.tint` and the text size, set at the root of each window (`themed()`): the surfaces of the theme, and the set and
/// weight of the outline icons. It grows only with what the pieces really read.
/// `accent` is the same color `.tint` carries, for a piece that has to mix it with black or white, which a `ShapeStyle` cannot do.
public struct PieceTheme: Equatable, Sendable {
    public var surfaces: ThemeSurfaces
    public var iconWeight: Double
    public var iconSet: IconSet
    public var fileIconSet: FileIconSet
    /// Whether a state is told apart by its shape and not by its color alone (Settings > Appearance): the state pieces draw its symbol.
    public var statesByShape = false

    public init(surfaces: ThemeSurfaces, iconWeight: Double, iconSet: IconSet, fileIconSet: FileIconSet = .defaultSet, statesByShape: Bool = false) {
        self.surfaces = surfaces
        self.iconWeight = iconWeight
        self.iconSet = iconSet
        self.fileIconSet = fileIconSet
        self.statesByShape = statesByShape
    }

    /// What a view outside any window of the app (a preview) reads: the default theme, in light.
    public static let standard = PieceTheme(
        surfaces: themeSurfaces(.carrier, scheme: .light, translucent: false), iconWeight: IconWeight.defaultWeight, iconSet: IconSet.defaultSet)

    public var accent: Color { surfaces.accent.map(Color.init) ?? .accentColor }

    /// The accent as numbers, for a piece that has to know how it reads (`SoftPill`): the theme's, or the one the person chose in the Mac's System Settings while
    /// the theme has none (what `.tint` carries), as it is in `scheme`.
    public func accentRGBA(_ scheme: ThemeScheme) -> RGBA {
        if let accent = surfaces.accent { return accent }
        var system = RGBA(hex: scheme == .dark ? Tokens.Accent.system.dark : Tokens.Accent.system.light)
        NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
            if let color = NSColor.controlAccentColor.usingColorSpace(.sRGB) {
                system = RGBA(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent)
            }
        }
        return system
    }

    /// The accent a main action is tinted with on glass (the New session pill, the message box's send button): darkened, so white reads on it and it is not as loud as the system's prominent button.
    public var accentGlass: Color { accent.mix(with: .black, by: 0.4) }

    /// The fill of the selected row of a sidebar list. On dark the accent is deepened, so the white words keep their contrast and it is not as
    /// loud as the accent itself; on light the accent at 45 % behind the dark words is already quiet.
    public func selectedRow(dark: Bool) -> Color { dark ? accent.mix(with: .black, by: 0.5).opacity(0.85) : accent.opacity(0.45) }

    /// The fill of the selected row of a group: a darker tone of the group's own colour, deepened on dark so the words keep their contrast, and the colour
    /// deepened and at about half on light; a row in no group (`group` nil) wears the person's.
    public func selectedRow(dark: Bool, group: Color?) -> Color {
        guard let group else { return selectedRow(dark: dark) }
        let shade = dark ? Self.groupRowShade.dark : Self.groupRowShade.light
        return group.mix(with: .black, by: shade.darken).opacity(shade.alpha)
    }

    /// How a group's colour is deepened and how opaque it is as the fill of its chosen row, in light and in dark.
    static let groupRowShade = (light: (darken: 0.3, alpha: 0.5), dark: (darken: 0.4, alpha: 0.95))

    /// The accent as text on its own tinted piece (the chosen filter, the chosen segment): a little lifted in the dark and deepened in the light, so it keeps its contrast.
    public func accentInk(_ scheme: ColorScheme) -> Color { accent.mix(with: scheme == .dark ? .white : .black, by: scheme == .dark ? 0.3 : 0.2) }
}

extension EnvironmentValues {
    /// The person's text size, for `scaledFont` and the pieces that size things by it.
    @Entry public var textScale = TypeScale()
    @Entry public var pieceTheme = PieceTheme.standard
}

/// The icon set and the weight of the outline icons the person chose, and whether states are told apart by shape, for the roots of the windows to read while
/// they draw: moving the slider or choosing another set in Appearance redraws every icon at once (the same way `TextSize` does for the text). Non-view code
/// that draws an icon reads it here too.
@Observable public final class IconAppearance {
    public static let shared = IconAppearance()

    public private(set) var set = IconSet.stored()
    public private(set) var fileSet = FileIconSet.stored()
    public private(set) var weight = IconWeight.stored()
    private(set) var statesByShape = AppPreferences().statesByShape

    private init() {
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [self] _ in
            let stored = IconSet.stored()
            if stored != set { set = stored }
            let storedFileSet = FileIconSet.stored()
            if storedFileSet != fileSet { fileSet = storedFileSet }
            let storedWeight = IconWeight.stored()
            if storedWeight != weight { weight = storedWeight }
            let storedByShape = AppPreferences().statesByShape
            if storedByShape != statesByShape { statesByShape = storedByShape }
        }
    }
}

/// The text size and the `PieceTheme` the person chose, on the environment below. Read in its own body, while the view draws, so a change reaches every
/// piece under it, whatever window it is in.
public struct PieceEnvironment: ViewModifier {
    public func body(content: Content) -> some View {
        let icons = IconAppearance.shared
        content
            .environment(\.textScale, TextSize.shared.scale)
            .environment(\.pieceTheme, PieceTheme(surfaces: AppTheme.shared.surfaces, iconWeight: icons.weight, iconSet: icons.set, fileIconSet: icons.fileSet, statesByShape: icons.statesByShape))
    }
}

extension IconImages {
    /// For the AppKit that draws an icon itself (an attachment, a layer): the icon in the set and at the weight now, with `bold` as `Glyph` has it. An SF
    /// Symbol comes at `pointSize` and the weight as the weight of its font, as `Glyph` draws it.
    public static func image(_ icon: AppIcon, bold: Bool = false, pointSize: CGFloat = 24) -> NSImage {
        let style = IconAppearance.shared
        return image(icon, set: style.set, weight: style.weight, bold: bold, pointSize: pointSize)
    }
}

extension Image {
    /// An icon of the interface to put inside a `Text` (`Text("\(Image(inline: .gitBranch)) main")`), where a view cannot go: sized in points to the text, in
    /// the set and weight now, and a template, so it takes the color of the text.
    @MainActor public init(inline icon: AppIcon, size: CGFloat = 11) {
        let style = IconAppearance.shared
        self.init(nsImage: IconImages.inline(icon, side: TextSize.shared.scale.size(size), set: style.set, weight: style.weight))
    }
}
