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
}

extension View {
    /// Puts the icon-only ↺ of the row `id` right after the title this is applied to, only while the row is modified; where the page gives no `\.settingsRestore`, or the row has no `id`,
    /// it is the title alone. The icon reads the preferences again whenever any changes, so it comes and goes as the value does.
    func restoreIcon(id: String?, title: String) -> some View { modifier(RestoreIcon(id: id, title: title)) }
}

private struct RestoreIcon: ViewModifier {
    let id: String?
    let title: String
    @Environment(\.settingsRestore) private var rows
    @State private var modified = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.pieceTheme) private var theme

    func body(content: Content) -> some View {
        if let rows, let id {
            HStack(spacing: Tokens.Space.s2) {
                content
                if modified {
                    Button { rows.restore(id) } label: {
                        Glyph(.rotate, size: 12, bold: true).foregroundStyle(theme.accentInk(scheme)).frame(width: 22, height: 22).contentShape(Circle())
                    }
                    .buttonStyle(RestoreIconStyle())
                    .accessibilityLabel(Copy.pieceRestoreRow(title: title))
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

/// Only pressed answers it: the pointer over it draws nothing, and keyboard focus is the system's.
private struct RestoreIconStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.5 : 1) }
}
