import CarrierCore
import SwiftUI

/// The one face of a button, in a variant and a size: a capsule or a rounded rectangle (`corners`; unsaid, a capsule, and rounded for a ghost button of
/// an icon alone and for a `bare` one). Its role is the system's (`Button(role: .destructive)` turns it red), and so are being disabled and its keyboard
/// shortcut. `iconOnly` makes it as wide as it is tall at least (give it an accessibility label); `loading` puts a spinner over the label, which keeps
/// its width, and takes no clicks. `selected` is for a button whose thing is open or on. A `Label` puts its icon before the words, or after them with
/// `trailingIcon`. A `link` takes the hand cursor.
public struct CarrierButtonStyle: ButtonStyle {
    public enum Variant: CaseIterable {
        /// The one main action of a form or a row, filled with the accent.
        case primary
        /// Every other button: a quiet neutral fill.
        case secondary
        /// Nothing until the pointer is over it: beside a message, in a header, in a sidebar.
        case ghost
        /// The main action of a header or of an empty state, on accent glass.
        case glass
        /// The other button beside a `glass` one (Cancel), on glass with no colour of its own.
        case neutralGlass
        /// Words in the accent, underlined under the pointer.
        case link
        /// A label that draws itself (a row, an icon in its own frame): the style only gives it the fill under the pointer.
        case bare
    }

    public enum Corners: CaseIterable { case capsule, rounded }

    public enum Size: CaseIterable {
        case small, regular, large
        /// As tall as the window toolbar's own buttons.
        case toolbar

        public var height: CGFloat {
            switch self {
            case .small: 24
            case .regular: 28
            case .large: 34
            case .toolbar: 36
            }
        }

        /// The size of an icon beside words in a button of this size.
        public var glyph: CGFloat {
            switch self {
            case .small, .regular: 12
            case .large: 14
            case .toolbar: 17
            }
        }

        /// The corner of a `rounded` button of this size.
        var radius: CGFloat {
            switch self {
            case .small: Tokens.Radius.small
            case .regular: Tokens.Radius.control
            case .large, .toolbar: Tokens.Radius.tile
            }
        }

        /// The size of an icon that is all a button has.
        public var iconOnlyGlyph: CGFloat {
            switch self {
            case .small: 14
            case .regular: 16
            case .large, .toolbar: 17
            }
        }

        var font: CGFloat {
            switch self {
            case .small: 12
            case .regular, .toolbar: 13
            case .large: 15
            }
        }

        var side: CGFloat {
            switch self {
            case .small: Tokens.Space.s10
            case .regular: Tokens.Space.s12
            case .large, .toolbar: Tokens.Space.s16
            }
        }
    }

    let variant: Variant
    let size: Size
    let iconOnly: Bool
    let loading: Bool
    let selected: Bool
    let trailingIcon: Bool
    let corners: Corners?
    /// The words' own colour, for a ghost button.
    let tint: Color?
    /// A ghost button that turns red under the pointer, as a choice that does not allow does.
    let danger: Bool

    public init(
        _ variant: Variant = .secondary, size: Size = .small, iconOnly: Bool = false, loading: Bool = false, selected: Bool = false,
        trailingIcon: Bool = false, corners: Corners? = nil, tint: Color? = nil, danger: Bool = false
    ) {
        self.variant = variant
        self.size = size
        self.iconOnly = iconOnly
        self.loading = loading
        self.selected = selected
        self.trailingIcon = trailingIcon
        self.corners = corners
        self.tint = tint
        self.danger = danger
    }

    public func makeBody(configuration: Configuration) -> some View { Face(style: self, configuration: configuration) }

    private struct Face: View {
        let style: CarrierButtonStyle
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var enabled
        @Environment(\.pieceTheme) private var theme
        @Environment(\.carrierGroup) private var group
        @State private var hovered = false

        private var destructive: Bool { configuration.role == .destructive }
        private var pressed: Bool { configuration.isPressed }
        private var over: Bool { hovered && enabled }
        private var grouped: Bool { group != nil }
        private var warns: Bool { style.danger && over }
        /// In a group the button leaves room inside the group's edge.
        private var height: CGFloat { grouped ? style.size.height - Tokens.Space.s6 : style.size.height }

        /// A capsule is a rounded rectangle whose radius is its height (SwiftUI clamps it to half). Inside a group the corner follows the group's, 3 pt in.
        private var shape: RoundedRectangle {
            let rounds = style.variant == .bare || (style.variant == .ghost && style.iconOnly)
            let corners = style.corners ?? group ?? (rounds ? .rounded : .capsule)
            return RoundedRectangle(cornerRadius: corners == .capsule ? height : style.size.radius - (grouped ? Tokens.Space.s3 : Tokens.Space.none))
        }

        private var dimmed: Double {
            if enabled { return 1 }
            return switch style.variant {
            // its grey fill already says it is off
            case .primary: 1
            case .bare: 0.35
            default: 0.5
            }
        }

        var body: some View {
            sized
                .opacity(dimmed)
                #if os(macOS) // macOS only: `pointerStyle` is the Mac's pointer
                .pointerStyle(style.variant == .link && enabled ? .link : nil)
                #endif
                .allowsHitTesting(style.loading == false)
                .onPointerOver { hovered = $0 }
                .animation(.easeOut(duration: 0.12), value: hovered)
                .accessibilityAddTraits(style.selected ? .isSelected : [])
                .segmentSelected(style.selected)
        }

        private var words: some View {
            configuration.label
                .labelStyle(SideLabelStyle(trailing: style.trailingIcon))
                .scaledFont(style.size.font, weight: .medium)
                .underline(style.variant == .link && over)
                .foregroundStyle(ink)
                .opacity(style.loading ? 0 : 1)
                .overlay { if style.loading { ProgressView().controlSize(.small) } }
        }

        @ViewBuilder private var sized: some View {
            switch style.variant {
            // the label keeps its own type, colour, room and hit shape
            case .bare: configuration.label.background(shape.fill(fill))
            case .link: words
            default:
                let framed = words
                    .padding(.horizontal, style.iconOnly ? Tokens.Space.none : style.size.side)
                    .frame(minWidth: height, minHeight: height)
                    .contentShape(shape)
                if style.variant == .glass {
                    let glass = destructive ? Color.red.mix(with: .black, by: 0.15).opacity(0.9) : theme.accentGlass
                    framed.glassSurface(.regular.tint(glass).interactive(enabled), flat: glass, in: shape)
                } else if style.variant == .neutralGlass {
                    // a little of the text colour in the glass, so it has the weight of a button beside the accent one
                    let weight = Color.primary.opacity(pressed ? 0.2 : over ? 0.16 : 0.12)
                    framed.glassSurface(.regular.tint(weight).interactive(enabled), flat: weight, in: shape)
                } else {
                    framed.background(shape.fill(fill))
                }
            }
        }

        private var ink: Color {
            if style.selected { return theme.accent }
            return switch style.variant {
            case .primary: enabled ? .white : .secondary
            case .glass: .white
            case .secondary, .neutralGlass: destructive ? .red : .primary
            case .ghost: destructive || warns ? .red : style.tint ?? (over || grouped ? .primary : .secondary)
            case .link: destructive ? .red : theme.accent
            case .bare: .primary
            }
        }

        private var fill: Color {
            if style.selected, style.variant != .bare { return theme.accent.opacity(pressed ? 0.3 : over ? 0.24 : 0.18) }
            return switch style.variant {
            // the accent is a light pastel on the dark themes: darkened for the fill so the white words read over any theme
            case .primary:
                enabled
                    ? (destructive ? Color.red.mix(with: .black, by: 0.15) : theme.accent.mix(with: .black, by: 0.4))
                        .mix(with: .white, by: pressed ? 0 : over ? 0.08 : 0).opacity(pressed ? 0.8 : 1)
                    : Color.secondary.opacity(0.18)
            case .secondary: Color.primary.opacity(pressed ? 0.2 : over ? 0.15 : 0.09)
            case .ghost: (destructive || warns ? Color.red : Color.primary).opacity(pressed ? 0.16 : over ? 0.1 : 0)
            // a bare button's `selected` is a neutral fill: what it opened is beside it
            case .bare: Color.primary.opacity(enabled ? (pressed ? 0.2 : style.selected ? (over ? 0.2 : 0.15) : over ? 0.1 : 0) : 0)
            case .glass, .neutralGlass, .link: .clear
            }
        }
    }
}

/// The words of a button with the icon it may have.
@MainActor @ViewBuilder public func buttonWords(_ title: String, icon: AppIcon?, size: CGFloat = 12) -> some View {
    if let icon { Label(title, icon: icon, size: size) } else { Text(title) }
}

/// The icon before the words or after them, close to them. Its side of the button gets 2 pt less, since an icon carries air of its own.
private struct SideLabelStyle: LabelStyle {
    let trailing: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Tokens.Space.s5) {
            if trailing {
                configuration.title
                configuration.icon.padding(.trailing, -Tokens.Space.s2)
            } else {
                configuration.icon.padding(.leading, -Tokens.Space.s2)
                configuration.title
            }
        }
    }
}

extension EnvironmentValues {
    /// The corners of the `CarrierButtonGroup` around a button, nil outside one.
    @Entry var carrierGroup: CarrierButtonStyle.Corners?
}

extension ButtonStyle where Self == CarrierButtonStyle {
    public static func carrier(
        _ variant: CarrierButtonStyle.Variant = .secondary, size: CarrierButtonStyle.Size = .small, iconOnly: Bool = false, loading: Bool = false,
        selected: Bool = false, trailingIcon: Bool = false, corners: CarrierButtonStyle.Corners? = nil, tint: Color? = nil, danger: Bool = false
    ) -> Self {
        CarrierButtonStyle(
            variant, size: size, iconOnly: iconOnly, loading: loading, selected: selected, trailingIcon: trailingIcon, corners: corners, tint: tint, danger: danger)
    }
}
