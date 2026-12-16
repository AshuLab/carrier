import CarrierCore
import SwiftUI

/// A word with its icon for a glass pill of the toolbar: 12 pt type, the pill's height, a quiet fill under the pointer, the count of what is
/// applied as a small accent capsule, and the icon turning while `spinning`. The caller puts the glass on the pill (`.glassSurface(in: .capsule)`, on the button or on the row of buttons that share one) and hides the toolbar's own (`sharedBackgroundVisibility(.hidden)`):
/// the toolbar's glass is taller than these labels need and cannot be made smaller.
public struct ToolbarPillButton: View {
    public static let height = CarrierButtonStyle.Size.regular.height
    /// The height of the toolbar's own buttons (the sidebar's, ‹ ›): the buttons that stand beside them on glass of their own are this tall.
    public static let toolbarHeight = CarrierButtonStyle.Size.toolbar.height
    /// The size of an icon on glass that tall, as the toolbar's own buttons draw theirs.
    public static let toolbarGlyph = CarrierButtonStyle.Size.toolbar.glyph

    let title: String
    var icon: AppIcon?
    /// An image in the place of the symbol (the GitHub mark).
    var mark: Image?
    var badge = 0
    var spinning = false
    /// The icon's own colour (Stop's red); the words keep the text colour.
    var iconTint: Color?
    let action: () -> Void

    public init(
        title: String,
        icon: AppIcon? = nil,
        mark: Image? = nil,
        badge: Int = 0,
        spinning: Bool = false,
        iconTint: Color? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.icon = icon
        self.mark = mark
        self.badge = badge
        self.spinning = spinning
        self.iconTint = iconTint
        self.action = action
    }
    public var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Space.s5) {
                if let mark {
                    mark.renderingMode(.template).resizable().scaledToFit().frame(width: 12, height: 12)
                } else if let icon {
                    Glyph(icon, size: 12).foregroundStyle(iconTint ?? .primary).glyphSpinning(spinning)
                }
                Text(title).scaledFont(12, weight: .medium)
                if badge > 0 {
                    Text("\(badge)").scaledFont(10, weight: .semibold).monospacedDigit().foregroundStyle(.white)
                        .padding(.horizontal, Tokens.Space.s6).padding(.vertical, Tokens.Space.s1).background(Capsule().fill(.tint))
                        .accessibilityLabel(Copy.pieceFiltersApplied(count: badge))
                }
            }
            .foregroundStyle(.primary)
        }
        .buttonStyle(.carrier(.ghost, size: .regular))
    }
}
