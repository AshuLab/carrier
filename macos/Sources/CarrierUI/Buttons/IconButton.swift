import CarrierCore
import SwiftUI

/// A 24-point button with an accessible name and a tooltip, drawn in `HoverFillButtonStyle`; `why` is the tooltip and the hint while it is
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
        action: @escaping () -> Void
    ) {
        self.icon = icon
        self.name = name
        self.enabled = enabled
        self.why = why
        self.shortcut = shortcut
        self.pressed = pressed
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Glyph(icon, size: 14).frame(width: Self.side, height: Self.side).contentShape(Rectangle())
        }
        .buttonStyle(HoverFillButtonStyle(open: pressed))
        .disabled(enabled == false)
        .tooltip(enabled ? name + (shortcut.map { " (\($0))" } ?? "") : why ?? name)
        .accessibilityLabel(name)
        .accessibilityHint(enabled ? "" : why ?? "")
        .accessibilityAddTraits(pressed ? .isSelected : [])
    }
}
