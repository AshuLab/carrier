import CarrierCore
import SwiftUI

/// A button that is an icon, with an accessible name and a tooltip; `why` is the tooltip and the hint while it is disabled. `pressed` is drawn while
/// what it opened is open. In a list row it runs its action and does not select the row.
public struct IconButton: View {
    public enum Size {
        /// 24 pt with a 14 pt icon: a row, a field, a sidebar's header.
        case row
        /// 18 pt round with a 9 pt icon and a fill at rest: inside a chip or a line of text.
        case mini
        /// 30 pt round with a 16 pt icon: the window's header.
        case large
        case control
        /// A wide 28 pt one with a 12 pt icon, on a glass strip the caller draws.
        case bar
        /// As `bar`, with a 15 pt icon: in a capsule of the window's header.
        case header
        /// A wide one as tall as the toolbar's own buttons.
        case toolbar
    }

    let icon: AppIcon
    let name: String
    var enabled = true
    var why: String?
    /// Shown after the name in the tooltip.
    var shortcut: String?
    var pressed = false
    var size = Size.row
    /// A round button with a fill at rest: the actions of a row of a page, larger with `control`.
    var filled = false
    /// A `row` button whose fill under the pointer is a circle: beside capsules.
    var round = false
    let action: () -> Void

    /// The side of a `row` button: what a row that reserves room for its hover actions (a host's header) is as tall as.
    public static let side: CGFloat = 24

    public init(
        icon: AppIcon,
        name: String,
        enabled: Bool = true,
        why: String? = nil,
        shortcut: String? = nil,
        pressed: Bool = false,
        size: Size = .row,
        filled: Bool = false,
        round: Bool = false,
        action: @escaping () -> Void
    ) {
        self.icon = icon
        self.name = name
        self.enabled = enabled
        self.why = why
        self.shortcut = shortcut
        self.pressed = pressed
        self.size = size
        self.filled = filled
        self.round = round
        self.action = action
    }

    public var body: some View {
        face
            .disabled(enabled == false)
            .tooltip(enabled ? name + (shortcut.map { " (\($0))" } ?? "") : why ?? name)
            .accessibilityLabel(name)
            .accessibilityHint(enabled ? "" : why ?? "")
            .accessibilityAddTraits(pressed ? .isSelected : [])
    }

    private var ink: AnyShapeStyle { pressed ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary) }

    @ViewBuilder private var face: some View {
        switch size {
        case .mini:
            Button(action: action) {
                Glyph(icon, size: 9, bold: true).frame(width: 18, height: 18).background(Circle().fill(Color.primary.opacity(0.12))).contentShape(Circle())
                    .fingerSquare()
            }
            .buttonStyle(.carrier(.bare, corners: .capsule))
        case .row, .large, .control:
            if filled {
                let fit: CarrierButtonStyle.Size = size == .row ? .regular : .large
                Button(action: action) {
                    Glyph(icon, size: size == .row ? 12 : 16).foregroundStyle(pressed ? AnyShapeStyle(.tint) : size == .row ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                        .frame(width: fit.height, height: fit.height)
                }
                .buttonStyle(.carrier(.secondary, size: fit, iconOnly: true, selected: pressed))
            } else {
                let side: CGFloat = size == .control ? CarrierButtonStyle.Size.large.height : size == .large ? 30 : Self.side
                Button(action: action) { Glyph(icon, size: size == .row ? 14 : 16).frame(width: side, height: side).contentShape(Rectangle()) }
                    .buttonStyle(.carrier(.bare, selected: pressed, corners: size == .row && round == false ? .rounded : .capsule))
            }
        case .bar, .header, .toolbar:
            let low = size != .toolbar
            Button(action: action) {
                Glyph(icon, size: size == .bar ? 12 : low ? 15 : 17).foregroundStyle(ink).padding(.horizontal, low ? Tokens.Space.s10 : Tokens.Space.s14)
            }
            .buttonStyle(.carrier(.ghost, size: low ? .regular : .toolbar, iconOnly: true, selected: pressed, corners: .capsule))
        }
    }
}
