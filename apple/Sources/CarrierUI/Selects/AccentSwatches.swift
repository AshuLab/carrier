import CarrierCore
import SwiftUI

/// The theme's own accent, the seven colors and, last, the disc for any color, which each platform opens its own way (`custom`); the chosen one has a ring.
/// A line says the first is the theme's and the others are choices of the person.
public struct AccentSwatches<Custom: View>: View {
    let theme: Theme
    let scheme: ThemeScheme
    @Binding var accent: AccentColor?
    let custom: Custom

    public init(theme: Theme, scheme: ThemeScheme, accent: Binding<AccentColor?>, @ViewBuilder custom: () -> Custom) {
        (self.theme, self.scheme, self._accent, self.custom) = (theme, scheme, accent, custom())
    }

    #if os(iOS)
    private let spacing = Tokens.Space.none // the gaps share the row
    private let dividerHeight: CGFloat = 24
    #else
    private let spacing = Tokens.Space.s8
    private let dividerHeight: CGFloat = 18
    private let dividerRoom = Tokens.Space.s4
    #endif

    public var body: some View {
        HStack(spacing: spacing) {
            themes
            gap
            divider
            ForEach(AccentColor.allCases, id: \.self) { option in
                gap
                swatch(option.title(), color: Color(option.color), chosen: accent == option) { accent = option }
            }
            gap
            custom
        }
    }

    /// The theme's own color. On the Mac it says so in a word, or it reads as an eighth color; a phone's row has no room for it.
    @ViewBuilder private var themes: some View {
        let name = Copy.appearanceAccentName(theme: theme.title())
        let color = themeSurfaces(theme, scheme: scheme, translucent: false).accent.map(Color.init) ?? .accentColor
        #if os(iOS)
        swatch(name, color: color, chosen: accent == nil) { accent = nil }
        #else
        Button { accent = nil } label: {
            HStack(spacing: Tokens.Space.s6) {
                Circle().fill(color).frame(width: 14, height: 14)
                Text(Copy.appearanceTheme()).scaledFont(12).fixedSize()
            }
            .padding(.horizontal, Tokens.Space.s10).frame(height: 24)
            .background(Capsule().fill(Color.primary.opacity(accent == nil ? 0.12 : 0.07)))
            .overlay(Capsule().strokeBorder(accent == nil ? Color.primary.opacity(0.7) : .clear, lineWidth: 2))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).tooltip(name).accessibilityLabel(name).accessibilityAddTraits(accent == nil ? .isSelected : [])
        #endif
    }

    /// The line between the theme's own color and the others; the phone's is stronger than the Mac's, which a dark card all but hides.
    @ViewBuilder private var divider: some View {
        #if os(iOS)
        Rectangle().fill(Color.primary.opacity(0.35)).frame(width: 1, height: dividerHeight)
        #else
        SettingsDivider(vertical: true).frame(height: dividerHeight).padding(.horizontal, dividerRoom)
        #endif
    }

    /// The discs share the width of a phone's row.
    @ViewBuilder private var gap: some View {
        #if os(iOS)
        Spacer(minLength: 0)
        #endif
    }

    private func swatch(_ name: String, color: Color, chosen: Bool, choose: @escaping () -> Void) -> some View {
        ColorDisc(name, chosen: chosen, face: { Circle().fill(color) }, action: choose)
    }
}

/// One disc that is a button, the chosen one with a ring: the piece of the accent's swatches and of a terminal color that may follow the theme.
public struct ColorDisc<Face: View>: View {
    let name: String
    let help: String
    let chosen: Bool
    let face: Face
    let action: () -> Void

    public init(_ name: String, help: String? = nil, chosen: Bool, @ViewBuilder face: () -> Face, action: @escaping () -> Void) {
        self.name = name
        self.help = help ?? name
        self.chosen = chosen
        self.face = face()
        self.action = action
    }

    #if os(iOS)
    private let side: CGFloat = 25
    #else
    private let side: CGFloat = 18
    #endif

    public var body: some View {
        Button(action: action) {
            face.frame(width: side, height: side)
                .padding(Tokens.Space.s3).overlay(Circle().strokeBorder(chosen ? Color.primary.opacity(0.7) : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain).tooltip(help).accessibilityLabel(name).accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// The face of a `ColorDisc` that opens the color panel: a plus while no color was picked, and then that color.
public struct AnyColorFace: View {
    let picked: Color?

    public init(picked: Color?) { self.picked = picked }

    public var body: some View {
        ZStack {
            Circle().fill(picked ?? Color.primary.opacity(0.1))
            if picked == nil { Glyph(.plus, size: 10, bold: true).foregroundStyle(.secondary) }
        }
    }
}
