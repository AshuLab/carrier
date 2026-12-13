import CarrierCore
import SwiftUI

/// A word with its icon for a glass pill of the toolbar: 12 pt type, the pill's height, a quiet fill under the pointer, the count of what is
/// applied as a small accent capsule, and the icon turning while `spinning`. The caller puts the glass on the pill (`.glassSurface(in: .capsule)`, on the button or on the row of buttons that share one) and hides the toolbar's own (`sharedBackgroundVisibility(.hidden)`):
/// the toolbar's glass is taller than these labels need and cannot be made smaller.
public struct ToolbarPillButton: View {
    public static let height: CGFloat = 28
    /// The height of the toolbar's own buttons (the sidebar's, ‹ ›): the buttons that stand beside them on glass of their own are this tall.
    public static let toolbarHeight: CGFloat = 36
    /// The size of an icon on glass that tall, as the toolbar's own buttons draw theirs.
    public static let toolbarGlyph: CGFloat = 17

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
    @State private var hovered = false
    @Environment(\.isEnabled) private var enabled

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
            .padding(.horizontal, Tokens.Space.s12).frame(height: Self.height)
            .background(Capsule().fill(Color.primary.opacity(hovered && enabled ? 0.1 : 0)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).onHover { hovered = $0 }
        .opacity(enabled ? 1 : 0.5)
        .animation(.easeOut(duration: 0.12), value: hovered)
    }
}

/// Accent glass capsule pill button at `ToolbarPillButton.height` (28 pt), shared between headers and primary empty-state CTAs.
public struct AccentGlassPillButton: View {
    @Environment(\.pieceTheme) private var theme
    let title: String
    var icon: AppIcon? = nil
    let action: () -> Void

    public init(title: String, icon: AppIcon? = nil, action: @escaping () -> Void) { self.title = title; self.icon = icon; self.action = action }
    @Environment(\.isEnabled) private var enabled

    public var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Space.s5) {
                if let icon { Glyph(icon, size: 11) }
                Text(title).scaledFont(12, weight: .medium)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, Tokens.Space.s14)
            .frame(height: ToolbarPillButton.height)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        // off: dimmed, and the glass does not answer the pointer, as the other toolbar pills do
        .glassSurface(.regular.tint(theme.accentGlass).interactive(enabled), flat: theme.accentGlass, in: .capsule)
        .opacity(enabled ? 1 : 0.45)
    }
}

/// Compact icon-only button sized to `ToolbarPillButton.height` (28 pt) for grouped `.glassSurface(in: .capsule)` toolbars.
public struct ToolbarGlassIconButton: View {
    let icon: AppIcon
    /// What the button opened is open: a fill of the accent under the icon, so the state is not the color of the icon alone.
    var active = false
    /// As tall as the toolbar's own buttons (`ToolbarPillButton.toolbarHeight`), for a button that stands beside them.
    var tall = false
    let name: String
    let action: () -> Void

    public init(
        icon: AppIcon,
        active: Bool = false,
        tall: Bool = false,
        name: String,
        action: @escaping () -> Void
    ) {
        self.icon = icon
        self.active = active
        self.tall = tall
        self.name = name
        self.action = action
    }
    @State private var hovered = false
    @Environment(\.isEnabled) private var enabled

    public var body: some View {
        Button(action: action) {
            Glyph(icon, size: tall ? ToolbarPillButton.toolbarGlyph : 12)
                .foregroundStyle(active ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .padding(.horizontal, tall ? Tokens.Space.s14 : Tokens.Space.s10)
                .frame(height: tall ? ToolbarPillButton.toolbarHeight : ToolbarPillButton.height)
                .background(Capsule().fill(active ? AnyShapeStyle(.tint.opacity(0.18)) : AnyShapeStyle(Color.primary.opacity(hovered && enabled ? 0.1 : 0))))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .opacity(enabled ? 1 : 0.5)
        .animation(.easeOut(duration: 0.12), value: hovered)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(active ? .isSelected : [])
        .segmentSelected(active)
    }
}

/// The header's Search toggle, which opens in place into a 220 pt search field on a quiet flat capsule: the button's own width grows to the field's while the two cross-fade, and
/// what is beside it moves over with it (the width is this view's own, so the row follows each frame of it), and the same way back.
public struct ToolbarSearchField: View {
    @Binding var query: String?
    let placeholder: String
    let focused: FocusState<Bool>.Binding
    var onDismiss: (() -> Void)? = nil
    /// What the closed button measures, so the width has a number to leave from and come back to.
    @State private var closedWidth: CGFloat?
    @State private var closeHovered = false

    public init(
        query: Binding<String?>,
        placeholder: String,
        focused: FocusState<Bool>.Binding,
        onDismiss: (() -> Void)? = nil
    ) {
        self._query = query
        self.placeholder = placeholder
        self.focused = focused
        self.onDismiss = onDismiss
    }

    private static let openWidth: CGFloat = 220

    public var body: some View {
        let open = query != nil
        ZStack {
            if open {
                field.transition(.opacity)
            } else {
                ToolbarPillButton(title: Copy.pieceSearch(), icon: .search) {
                    query = ""
                    focused.wrappedValue = true
                }
                .fixedSize()
                .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { closedWidth = $0 }
                .transition(.opacity)
            }
        }
        .frame(width: open ? Self.openWidth : closedWidth, height: ToolbarPillButton.height)
        .background(Capsule().fill(Color.primary.opacity(open ? 0.07 : 0)))
        .clipShape(Capsule())
        .animation(.smooth(duration: 0.25), value: open)
    }

    private var field: some View {
        HStack(spacing: Tokens.Space.s6) {
            Glyph(.search)
                .foregroundStyle(.secondary)
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
            TextField(placeholder, text: Binding(get: { query ?? "" }, set: { query = $0 }))
                .textFieldStyle(.plain)
                .scaledFont(12)
                .focused(focused)
                .onKeyPress(.escape) {
                    dismiss()
                    return .handled
                }
            // the sidebar search's clear button (`SidebarSearchField`): the same glyph at its size, brighter under the pointer
            Button(action: dismiss) {
                Glyph(.closeCircleFilled).foregroundStyle(closeHovered ? .primary : .secondary)
            }
            .buttonStyle(.plain)
            .onHover { closeHovered = $0 }
            .help(Copy.pieceCloseSearchHelp())
            .accessibilityLabel(Copy.pieceCloseSearch())
        }
        .padding(.horizontal, Tokens.Space.s12)
        .frame(width: Self.openWidth)
    }

    private func dismiss() {
        query = nil
        onDismiss?()
    }
}
