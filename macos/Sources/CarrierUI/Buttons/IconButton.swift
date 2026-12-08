import CarrierCore
import SwiftUI

/// A 24-point button (30, with a bigger glyph and a round hover fill, when `large`: the window header's) with an accessible name and a tooltip, drawn in `HoverFillButtonStyle`; `why` is the tooltip and the hint while it is
/// disabled. In a list row it runs its action and does not select the row.
public struct IconButton: View {
    let icon: AppIcon
    let name: String
    var enabled = true
    var why: String?
    /// Shown after the name in the tooltip.
    var shortcut: String?
    /// Drawn while what the button opened is open.
    var pressed = false
    /// The header's size: a 16-point glyph in 30 points, its fill a circle.
    var large = false
    let action: () -> Void

    /// The side of the button's square: what a row that reserves room for its hover actions (a host's header) is as tall as.
    public static let side: CGFloat = 24

    public init(
        icon: AppIcon,
        name: String,
        enabled: Bool = true,
        why: String? = nil,
        shortcut: String? = nil,
        pressed: Bool = false,
        large: Bool = false,
        action: @escaping () -> Void
    ) {
        self.icon = icon
        self.name = name
        self.enabled = enabled
        self.why = why
        self.shortcut = shortcut
        self.pressed = pressed
        self.large = large
        self.action = action
    }

    private var side: CGFloat { large ? 30 : 24 }

    public var body: some View {
        Button(action: action) {
            Glyph(icon, size: large ? 16 : 14).frame(width: side, height: side).contentShape(Rectangle())
        }
        .buttonStyle(HoverFillButtonStyle(open: pressed, radius: large ? side / 2 : Tokens.Radius.small))
        .disabled(enabled == false)
        .tooltip(enabled ? name + (shortcut.map { " (\($0))" } ?? "") : why ?? name)
        .accessibilityLabel(name)
        .accessibilityHint(enabled ? "" : why ?? "")
        .accessibilityAddTraits(pressed ? .isSelected : [])
    }
}
