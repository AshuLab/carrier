#if os(macOS)
import CarrierCore
import SwiftUI

/// What a page that restores its rows gives them: whether the row called `id` is modified, and what takes it back to its default. Set once for the page
/// (`\.settingsRestore`); `SettingsTabRow` and `SettingsStackedRow` then show the ↺ of their own row, whatever group it is in.
public struct SettingsRowRestore {
    let isModified: (String) -> Bool
    let restore: (String) -> Void

    public init(isModified: @escaping (String) -> Bool, restore: @escaping (String) -> Void) { (self.isModified, self.restore) = (isModified, restore) }
}

extension EnvironmentValues {
    @Entry public var settingsRestore: SettingsRowRestore?
    /// Whether the pointer is over the row the view is in: the ↺ of a modified row shows only then.
    @Entry var restoreRowHovered = false
}

extension View {
    /// Puts the icon-only ↺ of the row `id` right after the title this is applied to, only while the row is modified and the pointer is over the row (`restoreHover`); where the page gives no
    /// `\.settingsRestore`, or the row has no `id`, it is the title alone. The icon reads the preferences again whenever any changes, so it comes and goes as the value does.
    func restoreIcon(id: String?, title: String) -> some View { modifier(RestoreIcon(id: id, title: title)) }

    /// Tells the ↺ of the row this is applied to whether the pointer is over the row, the whole of it and not only the title.
    func restoreHover() -> some View { modifier(RestoreHover()) }
}

private struct RestoreHover: ViewModifier {
    @State private var hovered = false

    func body(content: Content) -> some View {
        content.contentShape(Rectangle()).onHover { hovered = $0 }.environment(\.restoreRowHovered, hovered)
    }
}

private struct RestoreIcon: ViewModifier {
    let id: String?
    let title: String
    @Environment(\.settingsRestore) private var rows
    @State private var modified = false
    @Environment(\.restoreRowHovered) private var rowHovered

    func body(content: Content) -> some View {
        if let rows, let id {
            HStack(spacing: Tokens.Space.s8) {
                content
                if modified {
                    RestoreButton(title: title) { rows.restore(id) }
                    // laid out whether or not it shows, so the title does not move as the pointer comes in; hidden, it takes no click
                    .opacity(rowHovered ? 1 : 0).allowsHitTesting(rowHovered)
                    .animation(.easeOut(duration: 0.12), value: rowHovered)
                    // a title that wraps keeps the icon on its last line's end without growing the row
                    .padding(.vertical, -Tokens.Space.s4)
                }
            }
            .onAppear { modified = rows.isModified(id) }
            .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in modified = rows.isModified(id) }
        } else {
            content
        }
    }
}

/// The round ↺ of something that was changed and can go back to its default.
public struct RestoreButton: View {
    let title: String
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.pieceTheme) private var theme

    public init(title: String, action: @escaping () -> Void) { (self.title, self.action) = (title, action) }

    public var body: some View {
        Button(action: action) {
            Glyph(.rotate, size: 12, bold: true).foregroundStyle(theme.accentInk(scheme)).frame(width: 18, height: 18)
                .background(Circle().fill(theme.accent.opacity(0.22)))
                .contentShape(Circle())
        }
        .buttonStyle(RestoreIconStyle())
        .accessibilityLabel(Copy.pieceRestoreRow(title: title))
    }
}

/// Only pressed answers it: the pointer over it draws nothing, and keyboard focus is the system's.
private struct RestoreIconStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.5 : 1) }
}
#endif
